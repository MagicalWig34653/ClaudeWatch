import XCTest
@testable import ClaudeWatchCore

final class StatusPaletteTests: XCTestCase {
    /// Window, grouped form row, sidebar and tinted attention card backgrounds.
    private let lightBackgrounds: [UInt32] = [0xFFFFFF, 0xECECEC, 0xFDF4EB]
    private let darkBackgrounds: [UInt32] = [0x1E1E1E, 0x2D2D2D, 0x34291F, 0x464646]

    func testContrastFormula() {
        XCTAssertEqual(StatusPalette.contrast(0x000000, 0xFFFFFF), 21, accuracy: 0.01)
    }

    func testEveryTextColorReachesMinimumContrast() {
        for color in StatusPalette.all {
            for background in lightBackgrounds {
                XCTAssertGreaterThanOrEqual(StatusPalette.contrast(color.light, background), 4.5, "\(color) on \(background)")
            }
            for background in darkBackgrounds {
                XCTAssertGreaterThanOrEqual(StatusPalette.contrast(color.dark, background), 4.5, "\(color) on \(background)")
            }
        }
    }
}
