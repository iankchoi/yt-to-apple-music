import LucyCore
import SwiftUI

struct SongView: View {
    @Bindable var form: SongForm
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var focus: Field?
    @State private var artwork: NSImage?
    @State private var windowSize = WindowLayout.usual

    enum Field { case link, song, artist, album }

    var body: some View {
        GeometryReader { window in
            let layout = WindowLayout(window: window.size)
            HStack(alignment: .top, spacing: WindowLayout.margin) {
                CoverView(form: form, artwork: artwork, size: layout.cover)
                details.frame(width: layout.details)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: window.size, initial: true) { windowSize = window.size }
        }
        .frame(minWidth: WindowLayout.smallest.width, maxWidth: .infinity,
               minHeight: WindowLayout.smallest.height, maxHeight: .infinity)
        .background { tint }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .onChange(of: form.cover) { artwork = form.cover.flatMap(NSImage.init(data:)) }
        .onChange(of: form.link) { form.linkChanged() }
        .onChange(of: form.song) { form.songChanged() }
        .onChange(of: form.artist) { form.artistChanged() }
        .onChange(of: form.phase) { announce() }
        .onAppear { focus = .link }
        .sheet(isPresented: Binding(
            get: { form.isFindingCover || form.coverToCrop != nil },
            set: { if !$0 { form.coverToCrop = nil; form.isFindingCover = false } }
        )) { CoverSheet(form: form, window: windowSize) }
    }

    // MARK: Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                linkField
                HStack {
                    note(form.linkProblem)
                    if form.canReadAgain { Button("Try Again") { form.linkChanged() } }
                }
                fields.zIndex(1)
                note(form.needsCheck ? "Check the song and artist" : nil)
            }
            .disabled(isBusy)
            // Text fields keep Return to themselves, so the button's shortcut doesn't reach them.
            .onSubmit { Task { await form.add() } }
            action
        }
    }

    private var isBusy: Bool {
        switch form.phase {
        case .working, .added: true
        case .editing, .failed: false
        }
    }

    private var linkField: some View {
        HStack(spacing: 8) {
            Image(systemName: "link").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Paste a YouTube link", text: $form.link)
                .textFieldStyle(.plain)
                .focused($focus, equals: .link)
            if form.isReadingTitle {
                ProgressView().controlSize(.small).accessibilityLabel("Reading the video title")
            } else if !form.link.isEmpty, !isBusy {
                Button("Clear link", systemImage: "xmark.circle.fill") { form.link = ""; focus = .link }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .font(.title3)
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(.quinary, in: Capsule())
        .overlay(Capsule().strokeBorder(.separator))
    }

    private var fields: some View {
        VStack(spacing: 0) {
            row("Song", text: $form.song, field: .song)
            Divider().padding(.leading, 14)
            ArtistField(form: form, focus: $focus).zIndex(1)
            Divider().padding(.leading, 14)
            row("Album", text: $form.album, field: .album)
        }
        // Behind the rows, so the outline never crosses the artist list.
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
        .background(.quinary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func row(_ name: String, text: Binding<String>, field: Field) -> some View {
        FieldRow(name: name) {
            TextField("", text: text).textFieldStyle(.plain).labelsHidden()
                .focused($focus, equals: field).accessibilityLabel(name)
        }
    }

    /// Keeps its space when empty, so nothing jumps when a message appears.
    private func note(_ text: String?) -> some View {
        ZStack(alignment: .leading) {
            Color.clear
            if let text {
                Label { Text(text) } icon: { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
            }
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: 34, alignment: .leading)
    }

    // MARK: Adding

    @ViewBuilder private var action: some View {
        VStack(alignment: .leading, spacing: 12) {
            if form.phase == .added {
                HStack(spacing: 14) {
                    Label("Added to Apple Music", systemImage: "checkmark.circle.fill").foregroundStyle(.green).fontWeight(.medium)
                    Button("Add Another") { form.addAnother(); focus = .link }.keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
                .frame(minHeight: 40)
            } else {
                Button { Task { await form.tryAgain() } } label: {
                    HStack(spacing: 8) {
                        if case .working = form.phase { ProgressView().controlSize(.small) }
                        Text(actionTitle)
                    }
                }
                .buttonStyle(.borderedProminent).tint(.pink).controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)
                .disabled(!form.canAdd)
            }

            if case .working(.downloading(let part)) = form.phase, part > 0 {
                ProgressView(value: part).tint(.pink).accessibilityLabel("Download progress")
            }
            if case .failed(let error) = form.phase {
                Text(error.message).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if error == .musicNotAllowed {
                    Button("Open System Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                    }
                }
            }
        }
    }

    private var actionTitle: String {
        switch form.phase {
        case .working(.downloading): "Downloading…"
        case .working(.converting): "Preparing…"
        case .working(.addingToMusic): "Adding…"
        case .failed: "Try Again"
        case .editing, .added: "Add to Apple Music"
        }
    }

    private func announce() {
        switch form.phase {
        case .added: AccessibilityNotification.Announcement("Added to Apple Music").post()
        case .failed(let error): AccessibilityNotification.Announcement(error.message).post()
        default: break
        }
    }

    // MARK: Background

    @ViewBuilder private var tint: some View {
        if let artwork, !reduceTransparency {
            Image(nsImage: artwork).resizable().scaledToFill()
                .blur(radius: 90).opacity(0.38).scaleEffect(1.3)
                .ignoresSafeArea().accessibilityHidden(true)
        }
    }
}

struct FieldRow<Content: View>: View {
    let name: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            Text(name).foregroundStyle(.secondary).frame(width: 52, alignment: .leading).accessibilityHidden(true)
            content
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
    }
}
