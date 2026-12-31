import CoreGraphics
import Testing
@testable import LucyCore

@Suite struct WindowLayoutTests {
    @Test func usualSizeLooksAsDesigned() {
        let layout = WindowLayout(window: CGSize(width: 900, height: 560))
        #expect(layout.cover == 340)
        #expect(layout.details == 380)
    }
    @Test func coverGrowsWithTheWindow() {
        let layout = WindowLayout(window: CGSize(width: 1200, height: 760))
        #expect(layout.cover > 450)
        #expect(layout.details > 380)
    }
    @Test func hugeWindowsKeepComfortableSizes() {
        let layout = WindowLayout(window: CGSize(width: 3000, height: 1600))
        #expect(layout.cover == 640)
        #expect(layout.details == 520)
    }
    @Test(arguments: [760, 820, 900, 1000, 1300, 1710, 2560], [520, 560, 700, 1000, 1400])
    func everythingAlwaysFits(_ width: Int, _ height: Int) {
        let window = CGSize(width: width, height: height), layout = WindowLayout(window: window)
        #expect(layout.cover + layout.details + 3 * WindowLayout.margin <= window.width)
        // Room for the buttons under the cover.
        #expect(layout.cover + 42 + 2 * WindowLayout.margin <= window.height)
        #expect(layout.details >= 320)
        #expect(layout.cover >= 290)
    }
}
