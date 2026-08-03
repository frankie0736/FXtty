import AppKit

/// Transparent macOS window chrome with AppKit tab membership retained and
/// the native horizontal tab bar suppressed in favor of the content sidebar.
final class VerticalTabsTerminalWindow: TransparentTitlebarTerminalWindow {
    private var windowsObservation: NSKeyValueObservation?

    deinit {
        windowsObservation?.invalidate()
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        suppressNativeTabBar()
    }

    override func becomeMain() {
        super.becomeMain()
        suppressNativeTabBar()
    }

    override func mergeAllWindows(_ sender: Any?) {
        super.mergeAllWindows(sender)
        DispatchQueue.main.async { [weak self] in
            self?.suppressNativeTabBar()
        }
    }

    override func addTitlebarAccessoryViewController(
        _ childViewController: NSTitlebarAccessoryViewController
    ) {
        super.addTitlebarAccessoryViewController(childViewController)

        if isTabBar(childViewController) {
            DispatchQueue.main.async { [weak self] in
                self?.suppressNativeTabBar()
            }
        }
    }

    private func suppressNativeTabBar() {
        observeTabGroup()
        if tabGroup?.isTabBarVisible == true {
            toggleTabBar(nil)
        }
        terminalController?.verticalTabsModel.refresh()
    }

    private func observeTabGroup() {
        windowsObservation?.invalidate()
        windowsObservation = tabGroup?.observe(\.windows, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.suppressNativeTabBar() }
        }
    }
}
