import CoreGraphics

struct NotchHoverRegion {
    let bounds: CGRect

    init?(screen: CGRect, topInset: CGFloat, left: CGRect?, right: CGRect?, allowFlatScreen: Bool) {
        if topInset > 0 {
            guard let left, let right,
                  left.maxX >= screen.minX, right.minX <= screen.maxX,
                  left.maxX < right.minX else { return nil }
            bounds = CGRect(x: left.maxX, y: screen.maxY - topInset,
                            width: right.minX - left.maxX, height: topInset)
        } else {
            guard allowFlatScreen else { return nil }
            let halfWidth = min(96, screen.width * 0.15)
            bounds = CGRect(x: screen.midX - halfWidth, y: screen.maxY - 30,
                            width: 2 * halfWidth, height: 30)
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        point.x >= bounds.minX && point.x < bounds.maxX &&
            point.y >= bounds.minY && point.y <= bounds.maxY
    }
}
