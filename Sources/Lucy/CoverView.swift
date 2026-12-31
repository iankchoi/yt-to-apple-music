import LucyCore
import SwiftUI
import UniformTypeIdentifiers

/// The big cover, and the ways to choose one.
struct CoverView: View {
    let form: SongForm
    let artwork: NSImage?
    let size: CGFloat
    @State private var isChoosingFile = false
    @State private var isDropTarget = false

    private let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    var body: some View {
        VStack(spacing: 18) {
            picture
                .frame(width: size, height: size)
                .clipShape(shape)
                .overlay { if isDropTarget { shape.strokeBorder(.pink, lineWidth: 3) } }
                .shadow(color: .black.opacity(artwork == nil ? 0 : 0.28), radius: 17, y: 8)
                .accessibilityElement()
                .accessibilityLabel(artwork == nil ? "No cover yet" : "Album cover")
                .onDrop(of: [.fileURL, .image], isTargeted: $isDropTarget, perform: drop)
            HStack {
                Button("Find Cover", systemImage: "magnifyingglass") { form.isFindingCover = true }
                Button("Choose File", systemImage: "photo") { isChoosingFile = true }
            }
            if let problem = form.coverProblem {
                Text(problem).font(.callout).foregroundStyle(.secondary)
            }
        }
        .disabled(isBusy)
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.image]) { result in
            if case .success(let file) = result { use(file) } else { form.coverDidFail() }
        }
    }

    private var isBusy: Bool {
        switch form.phase {
        case .working, .added: true
        case .editing, .failed: false
        }
    }

    @ViewBuilder private var picture: some View {
        if let artwork {
            Image(nsImage: artwork).resizable().scaledToFill()
        } else {
            ZStack {
                Rectangle().fill(.quaternary)
                Image(systemName: "music.note").font(.system(size: size * 0.28, weight: .light)).foregroundStyle(.tertiary)
            }
        }
    }

    private func use(_ file: URL) {
        Task {
            let data = await Task.detached { try? Data(contentsOf: file) }.value
            if let data { form.useCover(data) } else { form.coverDidFail() }
        }
    }

    private func drop(_ items: [NSItemProvider]) -> Bool {
        guard !isBusy, let item = items.first else { return false }
        if item.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = item.loadObject(ofClass: URL.self) { file, _ in
                Task { @MainActor in if let file { use(file) } else { form.coverDidFail() } }
            }
        } else {
            _ = item.loadDataRepresentation(for: .image) { data, _ in
                Task { @MainActor in if let data { form.useCover(data) } else { form.coverDidFail() } }
            }
        }
        return true
    }
}

/// One sheet for searching and cropping, so going back from a crop returns to the same search.
struct CoverSheet: View {
    @Bindable var form: SongForm
    let window: CGSize

    var body: some View {
        ZStack {
            if form.isFindingCover {
                CoverSearchView(form: form)
                    .opacity(form.coverToCrop == nil ? 1 : 0)
                    .disabled(form.coverToCrop != nil)
            }
            if let image = form.coverToCrop {
                CropSheet(image: image, onDone: form.finishCrop, onCancel: form.cancelCrop)
            }
        }
        // A bigger window gives the search more room too.
        .frame(width: max(680, window.width - 180), height: max(460, window.height - 60))
    }
}
