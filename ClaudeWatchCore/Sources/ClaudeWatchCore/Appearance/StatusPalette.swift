import Foundation

/// Text colors for status and secondary information, as sRGB values.
/// The system colors are too faint on light backgrounds for small text.
public enum StatusPalette {
    public struct Pair: Sendable, Equatable {
        public let light: UInt32
        public let dark: UInt32
    }

    public static let running = Pair(light: 0x0A55B5, dark: 0x8CC8FF)
    public static let waiting = Pair(light: 0x8A4300, dark: 0xFFB340)
    public static let finished = Pair(light: 0x17642C, dark: 0x5BE079)
    public static let failed = Pair(light: 0xB0201A, dark: 0xFFA39C)
    public static let secondary = Pair(light: 0x55555A, dark: 0xBDBDC2)

    public static let all = [running, waiting, finished, failed, secondary]

    /// WCAG 2 contrast ratio between two sRGB colors.
    public static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let a = luminance(first), b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private static func luminance(_ rgb: UInt32) -> Double {
        let channel = { (shift: UInt32) -> Double in
            let value = Double((rgb >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}
