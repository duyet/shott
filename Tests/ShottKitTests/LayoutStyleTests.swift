import CoreGraphics
import Testing
@testable import Shott

struct LayoutStyleTests {
    @Test func aPhoneUprightKeepsTheBottomDock() {
        let chrome = LayoutChrome.fitting(CGSize(width: 393, height: 852))
        #expect(chrome.style == .stacked)
        #expect(chrome.columnWidth == LayoutStyle.readableWidth)
    }

    @Test func aPhoneOnItsSideUsesTheRail() {
        let chrome = LayoutChrome.fitting(CGSize(width: 852, height: 393))
        #expect(chrome.style == .rail)
        #expect(chrome.trayWidth == LayoutStyle.trayWidth)
        #expect(chrome.columnWidth == LayoutStyle.readableWidth)
    }

    @Test func theSmallestPhoneOnItsSideStillUsesTheRail() {
        #expect(LayoutChrome.fitting(CGSize(width: 667, height: 375)).style == .rail)
    }

    @Test func anIPadUprightCentersADockAndUsesTheScreen() {
        let chrome = LayoutChrome.fitting(CGSize(width: 1032, height: 1376))
        #expect(chrome.style == .wide)
        #expect(chrome.dockWidth == LayoutStyle.barWidth)
        #expect(chrome.columnWidth > LayoutStyle.readableWidth)
        #expect(chrome.columnWidth <= 960)
    }

    @Test func anIPadOnItsSideUsesTheRailSoThePictureKeepsItsHeight() {
        let chrome = LayoutChrome.fitting(CGSize(width: 1376, height: 1032))
        #expect(chrome.style == .rail)
        #expect(chrome.columnWidth > LayoutStyle.readableWidth)
    }

    @Test func aNarrowSplitStaysStacked() {
        let chrome = LayoutChrome.fitting(CGSize(width: 320, height: 800))
        #expect(chrome.style == .stacked)
        #expect(chrome.dockWidth < LayoutStyle.barWidth)
    }

    @Test func aResizedWindowFollowsItsNewSize() {
        // Stage Manager can stay a "regular" size class while the window goes from tall to wide.
        #expect(LayoutChrome.fitting(CGSize(width: 800, height: 900)).style == .wide)
        #expect(LayoutChrome.fitting(CGSize(width: 900, height: 640)).style == .rail)
        #expect(LayoutChrome.fitting(CGSize(width: 640, height: 900)).style == .stacked)
    }

    @Test func aNarrowLandscapeWindowShrinksTheTrayInsteadOfClippingIt() {
        let chrome = LayoutChrome.fitting(CGSize(width: 480, height: 320))
        #expect(chrome.style == .rail)
        #expect(chrome.trayWidth < LayoutStyle.trayWidth)
        #expect(chrome.trayWidth + 68 + 56 <= 480)
    }

    @Test func aTinyWindowDoesNotForceARailThatCannotFit() {
        #expect(LayoutChrome.fitting(CGSize(width: 300, height: 200)).style == .stacked)
    }
}
