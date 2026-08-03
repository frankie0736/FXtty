import Foundation
import Testing
@testable import Ghostty

struct VerticalTabsTests {
    private let homeURL = URL(fileURLWithPath: "/Users/tester", isDirectory: true)

    @Test func sidebarWidthIsClampedToLayoutBounds() {
        #expect(VerticalTabsLayout.clampWidth(0) == VerticalTabsLayout.collapsedWidth)
        #expect(VerticalTabsLayout.clampWidth(220) == 220)
        #expect(VerticalTabsLayout.clampWidth(500) == VerticalTabsLayout.maximumWidth)
    }

    @Test func directoryNameIsUsedForSidebarTitle() {
        let title = VerticalTabTitle.display(
            windowTitle: "tester@mac:~/github/ghostty",
            directoryURL: URL(fileURLWithPath: "/Users/tester/github/ghostty", isDirectory: true),
            homeDirectoryURL: homeURL
        )

        #expect(title == "ghostty")
    }

    @Test func homeAndRootKeepTheirCompactNames() {
        #expect(VerticalTabTitle.display(
            windowTitle: "tester@mac:~",
            directoryURL: homeURL,
            homeDirectoryURL: homeURL
        ) == "~")
        #expect(VerticalTabTitle.display(
            windowTitle: "tester@mac:/",
            directoryURL: URL(fileURLWithPath: "/", isDirectory: true),
            homeDirectoryURL: homeURL
        ) == "/")
    }

    @Test func windowTitleIsFallbackWithoutDirectory() {
        #expect(VerticalTabTitle.display(
            windowTitle: "ssh production",
            directoryURL: nil,
            homeDirectoryURL: homeURL
        ) == "ssh production")
    }
}
