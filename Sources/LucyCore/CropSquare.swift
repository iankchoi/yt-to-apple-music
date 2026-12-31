import CoreGraphics

/// The square part of a picture that becomes the cover. It always stays inside the picture.
public struct CropSquare: Equatable, Sendable {
    public private(set) var rect: CGRect
    public let bounds: CGSize

    public init(rect: CGRect, bounds: CGSize) {
        self.rect = rect
        self.bounds = bounds
    }

    public var largest: CGFloat { min(bounds.width, bounds.height) }
    public var smallest: CGFloat { (largest / 5).rounded() }

    public mutating func move(to origin: CGPoint) {
        rect.origin.x = min(max(0, origin.x), bounds.width - rect.width)
        rect.origin.y = min(max(0, origin.y), bounds.height - rect.height)
    }

    public mutating func resize(to side: CGFloat) {
        let side = min(max(smallest, side), largest)
        let corner = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        rect.size = CGSize(width: side, height: side)
        move(to: corner)
    }

    /// Drags one corner while the opposite corner stays where it is.
    public mutating func drag(right: Bool, bottom: Bool, to point: CGPoint) {
        let still = CGPoint(x: right ? rect.minX : rect.maxX, y: bottom ? rect.minY : rect.maxY)
        let wide = right ? point.x - still.x : still.x - point.x
        let tall = bottom ? point.y - still.y : still.y - point.y
        let room = min(right ? bounds.width - still.x : still.x, bottom ? bounds.height - still.y : still.y)
        let side = min(max(smallest, max(wide, tall)), room)
        rect = CGRect(x: right ? still.x : still.x - side, y: bottom ? still.y : still.y - side, width: side, height: side)
    }
}
