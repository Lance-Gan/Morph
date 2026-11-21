import Foundation

enum PanelPlacement {
    static func frame(size: CGSize, anchor: CGPoint, screen: CGRect) -> CGRect {
        let width = min(size.width, screen.width)
        let height = min(size.height, screen.height)
        let x = min(max(anchor.x - width / 2, screen.minX), screen.maxX - width)
        let y = min(max(anchor.y - height + 24, screen.minY), screen.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
