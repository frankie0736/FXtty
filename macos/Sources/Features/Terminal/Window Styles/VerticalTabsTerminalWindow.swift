import AppKit

/// Transparent macOS window chrome with AppKit tab membership retained and
/// the native horizontal tab bar suppressed in favor of the content sidebar.
final class VerticalTabsTerminalWindow: TransparentTitlebarTerminalWindow {
    override func addTitlebarAccessoryViewController(
        _ childViewController: NSTitlebarAccessoryViewController
    ) {
        super.addTitlebarAccessoryViewController(childViewController)

        guard isTabBar(childViewController),
              let index = titlebarAccessoryViewControllers.firstIndex(of: childViewController)
        else { return }

        removeTitlebarAccessoryViewController(at: index)
        terminalController?.verticalTabsModel.refresh()
    }
}
