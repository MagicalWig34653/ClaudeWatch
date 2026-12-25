import AppKit
import SwiftUI
import ClaudeWatchCore

/// `StatusPalette` as colors that follow the appearance.
extension ShapeStyle where Self == Color {
    static var statusRunning: Color { Color(StatusPalette.running) }
    static var statusWaiting: Color { Color(StatusPalette.waiting) }
    static var statusFinished: Color { Color(StatusPalette.finished) }
    static var statusFailed: Color { Color(StatusPalette.failed) }
    static var secondaryText: Color { Color(StatusPalette.secondary) }
}

private extension Color {
    init(_ pair: StatusPalette.Pair) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? pair.dark : pair.light
            return NSColor(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
                           green: CGFloat((rgb >> 8) & 0xFF) / 255,
                           blue: CGFloat(rgb & 0xFF) / 255,
                           alpha: 1)
        })
    }
}
