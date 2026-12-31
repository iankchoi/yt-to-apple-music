import LucyCore
import SwiftUI

/// The artist, with matching names listed underneath while typing.
struct ArtistField: View {
    @Bindable var form: SongForm
    var focus: FocusState<SongView.Field?>.Binding
    @State private var highlighted: Int?

    private var isOpen: Bool { focus.wrappedValue == .artist && !form.suggestions.isEmpty }

    var body: some View {
        FieldRow(name: "Artist") {
            TextField("", text: $form.artist).textFieldStyle(.plain).labelsHidden()
                .focused(focus, equals: .artist)
                .accessibilityLabel("Artist")
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.return) {
                    guard isOpen, let highlighted, form.suggestions.indices.contains(highlighted) else { return .ignored }
                    choose(form.suggestions[highlighted])
                    return .handled
                }
                .onKeyPress(.escape) {
                    guard isOpen else { return .ignored }
                    form.closeSuggestions()
                    return .handled
                }
        }
        .overlay(alignment: .topLeading) {
            if isOpen { list.offset(x: 66, y: 38) }
        }
        .onChange(of: form.suggestions) { highlighted = nil }
        .onChange(of: focus.wrappedValue) { if focus.wrappedValue != .artist { form.closeSuggestions() } }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(form.suggestions.enumerated()), id: \.offset) { index, name in
                Button { choose(name) } label: {
                    Text(name).lineLimit(1)
                        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                        .contentShape(Rectangle())
                        .background(highlighted == index ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(highlighted == index ? Color.white : .primary)
                }
                .buttonStyle(.plain)
                .onHover { if $0 { highlighted = index } }
            }
        }
        .padding(5)
        .frame(width: 270)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        guard isOpen else { return .ignored }
        let last = form.suggestions.count - 1
        highlighted = highlighted.map { min(max(0, $0 + step), last) } ?? (step > 0 ? 0 : last)
        return .handled
    }

    private func choose(_ name: String) {
        form.chooseArtist(name)
        highlighted = nil
    }
}
