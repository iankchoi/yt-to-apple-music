import CoreGraphics

/// How big the cover and the details are for a window size.
public struct WindowLayout: Equatable, Sendable {
    public static let margin: CGFloat = 44
    public static let smallest = CGSize(width: 760, height: 520)
    public static let usual = CGSize(width: 900, height: 560)

    public let cover: CGFloat
    public let details: CGFloat

    public init(window: CGSize) {
        let room = window.width - 3 * Self.margin
        cover = max(0, min(window.height - 220, room / 2, room - 320, 640)).rounded(.down)
        details = max(0, min(room - cover, max(380, cover * 1.05), 520)).rounded(.down)
    }
}
