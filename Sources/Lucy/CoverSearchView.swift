import LucyCore
import SwiftUI
import UniformTypeIdentifiers

/// A live image search. Any picture in it can become the cover.
struct CoverSearchView: View {
    @Bindable var form: SongForm
    @StateObject private var picker = CoverPicker()
    @AppStorage("imageSearch") private var engine = ImageSearch.google
    @State private var text = ""
    @State private var isDropTarget = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("Back", systemImage: "chevron.left") { picker.web.goBack() }
                    .labelStyle(.iconOnly).disabled(!picker.canGoBack).help("Back")
                TextField("Search for a cover", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(search)
                Picker("Search with", selection: $engine) {
                    ForEach(ImageSearch.allCases, id: \.self) { Text($0.rawValue) }
                }
                .labelsHidden().fixedSize()
            }
            .padding(12)
            Divider()
            if picker.isAskingForPerson {
                HStack {
                    Text("Google wants to check that you’re a person. Answer below, or use another search.")
                    Spacer()
                    Button("Switch to Bing") { engine = .bing }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                Divider()
            }
            page
            Divider()
            HStack(spacing: 12) {
                dropArea
                Button("Cancel") { form.isFindingCover = false }.keyboardShortcut(.cancelAction).controlSize(.large)
            }
            .padding(12)
        }
        .onAppear {
            text = form.coverSearchText
            picker.onPick = { data in if let data { form.useCover(data) } else { form.coverDidFail() } }
            search()
        }
        .onDisappear { picker.stop() }
        .onChange(of: engine) { search() }
        #if DEBUG
        .onAppear { Demo.picker = picker }
        #endif
    }

    private func search() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        picker.search(text, with: engine)
    }

    private var page: some View {
        ZStack {
            WebPage(web: picker.web)
            if picker.didFail {
                Text("Couldn’t load the search. Check your connection or try another search.")
                    .foregroundStyle(.secondary).padding(40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(.background)
            }
        }
    }

    private var dropArea: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return HStack(spacing: 8) {
            if picker.isGettingCover {
                ProgressView().controlSize(.small).accessibilityLabel("Getting the cover")
            } else if let problem = form.coverProblem {
                Label { Text(problem) } icon: { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
            } else {
                Text("Drop a cover here").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(isDropTarget ? AnyShapeStyle(.pink.opacity(0.15)) : AnyShapeStyle(.quinary), in: shape)
        .overlay(shape.strokeBorder(isDropTarget ? AnyShapeStyle(.pink) : AnyShapeStyle(.separator), style: StrokeStyle(lineWidth: 1, dash: isDropTarget ? [] : [5, 4])))
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .image, .url, .html], isTargeted: $isDropTarget, perform: drop)
    }

    private func drop(_ items: [NSItemProvider]) -> Bool {
        if let item = items.first, item.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = item.loadObject(ofClass: URL.self) { file, _ in
                let data = file.flatMap { $0.isFileURL ? try? Data(contentsOf: $0) : nil }
                Task { @MainActor in if let data { form.useCover(data) } else { picker.useDragged() } }
            }
        } else {
            picker.useDragged()
        }
        return true
    }
}
