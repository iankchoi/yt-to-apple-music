import LucyCore
import SwiftUI

/// Chooses the square part of a picture that isn't square.
struct CropSheet: View {
    let image: CoverImage
    let onDone: (CGRect) -> Void
    let onCancel: () -> Void
    @State private var crop: CropSquare
    @State private var dragStart: CGPoint?
    @State private var area = CGSize(width: 680, height: 390)

    init(image: CoverImage, onDone: @escaping (CGRect) -> Void, onCancel: @escaping () -> Void) {
        self.image = image
        self.onDone = onDone
        self.onCancel = onCancel
        _crop = State(initialValue: CropSquare(rect: image.centeredSquare, bounds: image.pixelSize))
    }

    /// Screen points per picture pixel.
    private var scale: CGFloat { min(area.width / image.pixelSize.width, area.height / image.pixelSize.height) }
    private var shown: CGSize { CGSize(width: image.pixelSize.width * scale, height: image.pixelSize.height * scale) }
    private var square: CGRect { crop.rect.applying(CGAffineTransform(scaleX: scale, y: scale)) }

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { room in
                picture
                    .frame(width: room.size.width, height: room.size.height)
                    .onChange(of: room.size, initial: true) { area = room.size }
            }
            HStack(spacing: 12) {
                Slider(value: Binding(get: { crop.rect.width }, set: { crop.resize(to: $0) }), in: crop.smallest...crop.largest) { Text("Size") }
                    .frame(width: 240)
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Use Cover") { onDone(crop.rect) }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(.pink)
            }
            .controlSize(.large)
        }
        .padding(20)
    }

    private var picture: some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: image.cgImage, scale: 1).resizable().interpolation(.high)
            Path { path in
                path.addRect(CGRect(origin: .zero, size: shown))
                path.addRect(square)
            }
            .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)
            Rectangle().strokeBorder(.white, lineWidth: 2)
                .contentShape(Rectangle())
                .frame(width: square.width, height: square.height)
                .offset(x: square.minX, y: square.minY)
                .gesture(moving)
                .focusable()
                .onMoveCommand(perform: nudge)
                .accessibilityLabel("Cover area")
            ForEach(0..<4) { corner in handle(right: corner % 2 == 1, bottom: corner > 1) }
        }
        .frame(width: shown.width, height: shown.height)
        .coordinateSpace(.named("picture"))
    }

    private var moving: some Gesture {
        DragGesture(coordinateSpace: .named("picture"))
            .onChanged { drag in
                let start = dragStart ?? crop.rect.origin
                dragStart = start
                crop.move(to: CGPoint(x: start.x + drag.translation.width / scale, y: start.y + drag.translation.height / scale))
            }
            .onEnded { _ in dragStart = nil }
    }

    private func handle(right: Bool, bottom: Bool) -> some View {
        Circle().fill(.white).frame(width: 12, height: 12).shadow(radius: 2)
            .frame(width: 28, height: 28).contentShape(Rectangle())
            .offset(x: (right ? square.maxX : square.minX) - 14, y: (bottom ? square.maxY : square.minY) - 14)
            .gesture(DragGesture(coordinateSpace: .named("picture")).onChanged {
                crop.drag(right: right, bottom: bottom, to: CGPoint(x: $0.location.x / scale, y: $0.location.y / scale))
            })
            .accessibilityHidden(true)
    }

    private func nudge(_ direction: MoveCommandDirection) {
        let step = crop.largest / 20, at = crop.rect.origin
        switch direction {
        case .left: crop.move(to: CGPoint(x: at.x - step, y: at.y))
        case .right: crop.move(to: CGPoint(x: at.x + step, y: at.y))
        case .up: crop.move(to: CGPoint(x: at.x, y: at.y - step))
        case .down: crop.move(to: CGPoint(x: at.x, y: at.y + step))
        @unknown default: break
        }
    }
}
