import LucyCore
import SwiftUI
import WebKit

/// The web page inside the cover search, plus the "Use as cover" button Lucy puts on its pictures.
@MainActor final class CoverPicker: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    @Published private(set) var isGettingCover = false
    @Published private(set) var didFail = false
    @Published private(set) var canGoBack = false
    /// The search engine wants proof that a person is searching.
    @Published private(set) var isAskingForPerson = false
    let web: WKWebView
    var onPick: (Data?) -> Void = { _ in }

    private var loading: Task<Void, Never>?
    private var watch: NSKeyValueObservation?
    /// Separate from the page's own scripts, so a page can't send Lucy anything.
    private static let world = WKContentWorld.defaultClient
    /// One session while Lucy is open, and nothing kept afterwards.
    private static let session = WKWebsiteDataStore.nonPersistent()

    override init() {
        let settings = WKWebViewConfiguration()
        settings.applicationNameForUserAgent = "Version/26.0 Safari/605.1.15"
        settings.websiteDataStore = Self.session
        settings.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
        web = WKWebView(frame: .zero, configuration: settings)
        super.init()
        settings.userContentController.add(WeakHandler(self), contentWorld: Self.world, name: "picker")
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.pageZoom = 0.8 // The panel is narrower than a browser window.
        watch = web.observe(\.canGoBack) { [weak self] web, _ in
            MainActor.assumeIsolated { self?.canGoBack = web.canGoBack }
        }
    }

    func search(_ text: String, with engine: ImageSearch) {
        stop()
        didFail = false
        web.load(URLRequest(url: engine.url(for: text)))
    }

    func stop() {
        loading?.cancel()
        isGettingCover = false
    }

    /// A picture from the page was dropped. The page knows which one.
    func useDragged() { web.evaluateJavaScript("window.lucyUseDragged()", in: nil, in: Self.world) }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let kind = body["kind"] as? String else { return }
        if kind == "waiting" { isGettingCover = true; return }
        guard let found = body["urls"] as? [String] else { return }
        let pick = CoverPick(candidates: found.compactMap(URL.init(string:)), page: web.url)
        loading?.cancel()
        isGettingCover = true
        loading = Task {
            let data = try? await pick.load()
            if Task.isCancelled { return }
            isGettingCover = false
            onPick(data)
        }
    }

    // Links that want a new window open here instead.
    func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        web.load(action.request)
        return nil
    }
    func webView(_ web: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { didFail = false }
    func webView(_ web: WKWebView, didCommit navigation: WKNavigation!) {
        isAskingForPerson = web.url?.host()?.hasSuffix("google.com") == true && web.url?.path().hasPrefix("/sorry") == true
    }
    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { web.reload() }

    private func failed(_ error: Error) {
        // Moving on to another page also counts as an error, but isn't a problem.
        if let error = error as? URLError, error.code != .cancelled { didFail = true }
    }

    /// The web view keeps its handlers forever, so it mustn't keep Lucy's picker too.
    private final class WeakHandler: NSObject, WKScriptMessageHandler {
        weak var target: CoverPicker?
        init(_ target: CoverPicker) { self.target = target }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(controller, didReceive: message)
        }
    }

    private static let script = #"""
    (() => {
      const send = message => webkit.messageHandlers.picker.postMessage(message);
      const isBig = image => image.clientWidth >= 90 && image.clientHeight >= 90;

      // Addresses for one picture, the original first and the small preview last.
      const addresses = image => {
        const found = [];
        const bing = image.closest('a.iusc');
        if (bing) { try { found.push(JSON.parse(bing.getAttribute('m')).murl); } catch {} }
        const shown = image.currentSrc || image.src;
        try { const original = new URL(shown).searchParams.get('u'); if (original && original.startsWith('http')) found.push(original); } catch {}
        found.push(shown);
        return found.filter(Boolean);
      };

      // Google only shows small previews. Opening one loads the original beside the results.
      const isPreview = address => !/^https?:/.test(address) || /(^|\.)(gstatic|google)\.com$/.test(new URL(address).hostname);
      const originals = () => [...document.images].map(i => i.currentSrc || i.src).filter(a => a && !isPreview(a));
      const googleOriginal = async image => {
        const before = new Set(originals());
        image.click();
        for (let tries = 0; tries < 20; tries++) {
          await new Promise(done => setTimeout(done, 150));
          const loaded = [...document.images].find(i => {
            const address = i.currentSrc || i.src;
            return address && !isPreview(address) && !before.has(address) && isBig(i) && i.naturalWidth >= 200;
          });
          if (loaded) return loaded.currentSrc || loaded.src;
        }
        return null;
      };

      const use = async image => {
        const urls = addresses(image);
        if (/(^|\.)google\./.test(location.hostname) && isPreview(urls[0])) {
          send({kind: 'waiting'});
          const original = await googleOriginal(image);
          if (original) urls.unshift(original);
        }
        send({kind: 'pick', urls});
      };

      const button = document.createElement('div');
      button.textContent = 'Use as cover';
      button.style.cssText = 'position:fixed;z-index:2147483647;display:none;background:#e0245e;color:#fff;font:600 12px -apple-system;line-height:16px;padding:6px 11px;border-radius:14px;cursor:pointer;box-shadow:0 2px 8px #0006';
      document.documentElement.appendChild(button);

      let current = null, dragged = null;
      const imageAt = event => document.elementsFromPoint(event.clientX, event.clientY).find(e => e.tagName === 'IMG' && isBig(e));
      document.addEventListener('mousemove', event => {
        if (event.target === button) return;
        current = imageAt(event);
        if (!current) { button.style.display = 'none'; return; }
        const place = current.getBoundingClientRect();
        button.style.left = Math.max(place.left, 0) + 8 + 'px';
        button.style.top = Math.max(place.top, 0) + 8 + 'px';
        button.style.display = 'block';
      }, true);
      document.addEventListener('scroll', () => button.style.display = 'none', true);
      for (const type of ['mousedown', 'mouseup', 'click']) button.addEventListener(type, event => {
        event.preventDefault();
        event.stopImmediatePropagation();
        if (type === 'click' && current) use(current);
      }, true);

      document.addEventListener('dragstart', event => dragged = imageAt(event), true);
      window.lucyUseDragged = () => { if (dragged) use(dragged); };
      window.lucyUseFirst = () => {
        const images = [...document.images].filter(isBig);
        if (images[0]) use(images[0]);
        return images.length;
      };
    })();
    """#
}

struct WebPage: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ web: WKWebView, context: Context) {}
}
