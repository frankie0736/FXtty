import AppKit
import Combine
import SwiftUI

enum VerticalTabsLayout {
    static let collapsedWidth: CGFloat = 44
    static let defaultWidth: CGFloat = 220
    static let maximumWidth: CGFloat = 420
    static let collapseSnapWidth: CGFloat = 76
    static let resizeHandleWidth: CGFloat = 7
    static let rowHeight: CGFloat = 34
}

enum VerticalTabsPreferences {
    static let widthKey = AppIdentity.identifier("vertical-tabs.width")
    static let lastExpandedWidthKey = AppIdentity.identifier("vertical-tabs.last-expanded-width")

    static var width: CGFloat {
        guard UserDefaults.ghostty.object(forKey: widthKey) != nil else {
            return VerticalTabsLayout.defaultWidth
        }

        return CGFloat(UserDefaults.ghostty.double(forKey: widthKey))
            .clamped(to: VerticalTabsLayout.collapsedWidth...VerticalTabsLayout.maximumWidth)
    }
}

enum VerticalTabTitle {
    static func display(
        windowTitle: String,
        directoryURL: URL?,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> String {
        guard let directoryURL else { return windowTitle }

        let standardizedURL = directoryURL.standardizedFileURL
        if standardizedURL == homeDirectoryURL.standardizedFileURL {
            return "~"
        }

        let directoryName = standardizedURL.lastPathComponent
        return directoryName.isEmpty ? standardizedURL.path : directoryName
    }
}

struct VerticalTabItem: Identifiable {
    let id: ObjectIdentifier
    let index: Int
    let title: String
    let fullTitle: String
    let isSelected: Bool
    let color: TerminalTabColor
    let window: Weak<NSWindow>

    var dragIdentifier: String { id.hexString }
}

/// A read-only projection of AppKit's tab group for the vertical tab sidebar.
/// `NSWindowTabGroup` remains authoritative for membership, order, and selection.
final class VerticalTabsModel: ObservableObject {
    @Published private(set) var items: [VerticalTabItem] = []

    private weak var controller: TerminalController?
    private weak var observedGroup: NSWindowTabGroup?
    private var groupWindowsObservation: NSKeyValueObservation?
    private var selectedWindowObservation: NSKeyValueObservation?
    private var windowMetadataObservations: [NSKeyValueObservation] = []
    private var notificationObservers: [NSObjectProtocol] = []

    init(controller: TerminalController) {
        self.controller = controller

        let center = NotificationCenter.default
        notificationObservers = [
            center.addObserver(
                forName: NSWindow.didBecomeKeyNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self,
                      let window = notification.object as? NSWindow,
                      window === self.controller?.window
                else { return }

                self.refresh()
            },
            center.addObserver(
                forName: TerminalWindow.terminalWillCloseNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            },
        ]

        refresh()
    }

    deinit {
        let center = NotificationCenter.default
        notificationObservers.forEach(center.removeObserver)
    }

    func refresh() {
        guard let window = controller?.window else {
            items = []
            return
        }

        if observedGroup !== window.tabGroup {
            observe(window.tabGroup)
        }

        let windows = window.tabGroup?.windows ?? [window]
        observeWindowMetadata(of: windows)
        let selectedWindow = window.tabGroup?.selectedWindow ?? window
        updateItems(windows: windows, selectedWindow: selectedWindow)
    }

    func select(_ item: VerticalTabItem) {
        guard let window = item.window.value else { return }
        window.makeKeyAndOrderFront(nil)
    }

    func newTab() {
        selectedController?.newTab(nil)
    }

    func close(_ item: VerticalTabItem) {
        guard let target = item.window.value,
              let targetController = target.windowController as? TerminalController
        else { return }

        target.tabGroup?.selectedWindow = target
        target.makeKeyAndOrderFront(nil)
        targetController.closeTab(nil)
    }

    func rename(_ item: VerticalTabItem) {
        guard let target = item.window.value,
              let targetController = target.windowController as? TerminalController
        else { return }

        target.tabGroup?.selectedWindow = target
        target.makeKeyAndOrderFront(nil)
        targetController.promptTabTitle()
    }

    func move(dragIdentifier: String, to target: VerticalTabItem) -> Bool {
        guard let source = items.first(where: { $0.dragIdentifier == dragIdentifier }),
              source.id != target.id,
              let sourceWindow = source.window.value
        else { return false }

        guard controller?.moveTab(sourceWindow, to: target.index) == true else {
            return false
        }
        refresh()
        return true
    }

    private var selectedController: TerminalController? {
        guard let ownerWindow = controller?.window else { return nil }
        let selected = ownerWindow.tabGroup?.selectedWindow ?? ownerWindow
        return selected.windowController as? TerminalController
    }

    private func observe(_ group: NSWindowTabGroup?) {
        groupWindowsObservation?.invalidate()
        selectedWindowObservation?.invalidate()
        observedGroup = group

        guard let group else { return }
        groupWindowsObservation = group.observe(\.windows, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        selectedWindowObservation = group.observe(\.selectedWindow, options: [.new]) { [weak self] group, _ in
            guard let self,
                  let window = self.controller?.window,
                  group.selectedWindow === window
            else { return }

            DispatchQueue.main.async { [weak self] in
                self?.refreshItemsOnly()
            }
        }
    }

    private func observeWindowMetadata(of windows: [NSWindow]) {
        windowMetadataObservations.forEach { $0.invalidate() }
        windowMetadataObservations = windows.flatMap { window in
            var observations = [
                window.observe(\.title, options: [.new]) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.refreshItemsOnly() }
                },
            ]

            if let controller = window.windowController as? BaseTerminalController {
                observations.append(controller.observe(\.currentDirectoryURL, options: [.new]) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.refreshItemsOnly() }
                })
            }

            return observations
        }
    }

    private func refreshItemsOnly() {
        guard let window = controller?.window else { return }
        let windows = window.tabGroup?.windows ?? [window]
        let selectedWindow = window.tabGroup?.selectedWindow ?? window
        updateItems(windows: windows, selectedWindow: selectedWindow)
    }

    private func updateItems(windows: [NSWindow], selectedWindow: NSWindow) {
        items = windows.enumerated().map { index, candidate in
            VerticalTabItem(
                id: ObjectIdentifier(candidate),
                index: index,
                title: VerticalTabTitle.display(
                    windowTitle: candidate.title,
                    directoryURL: (candidate.windowController as? BaseTerminalController)?.currentDirectoryURL
                ),
                fullTitle: candidate.title,
                isSelected: candidate === selectedWindow,
                color: (candidate as? TerminalWindow)?.tabColor ?? .none,
                window: Weak(candidate)
            )
        }
    }
}

struct VerticalTabsTerminalView<Content: View>: View {
    @ObservedObject var model: VerticalTabsModel
    @AppStorage(
        VerticalTabsPreferences.widthKey,
        store: .ghostty
    ) private var storedWidth = Double(VerticalTabsLayout.defaultWidth)
    @AppStorage(
        VerticalTabsPreferences.lastExpandedWidthKey,
        store: .ghostty
    ) private var lastExpandedWidth = Double(VerticalTabsLayout.defaultWidth)
    @State private var dragStartWidth: CGFloat?

    let content: Content

    init(model: VerticalTabsModel, @ViewBuilder content: () -> Content) {
        self.model = model
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 0) {
            VerticalTabsView(
                model: model,
                width: width,
                isCollapsed: isCollapsed,
                toggleCollapsed: toggleCollapsed
            )
            resizeHandle
            content
        }
    }

    private var width: CGFloat {
        CGFloat(storedWidth)
            .clamped(to: VerticalTabsLayout.collapsedWidth...VerticalTabsLayout.maximumWidth)
    }

    private var isCollapsed: Bool {
        width <= VerticalTabsLayout.collapsedWidth
    }

    private var resizeHandle: some View {
        ZStack {
            Color.clear
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1)
        }
        .frame(width: VerticalTabsLayout.resizeHandleWidth)
        .contentShape(Rectangle())
        .help("Drag to resize tabs")
        .accessibilityLabel("Resize Tabs Sidebar")
        .accessibilityIdentifier("VerticalTabsResizeHandle")
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let startWidth = dragStartWidth ?? width
                    if dragStartWidth == nil {
                        dragStartWidth = startWidth
                    }

                    setWidth(startWidth + value.translation.width)
                }
                .onEnded { _ in
                    if width < VerticalTabsLayout.collapseSnapWidth {
                        storedWidth = Double(VerticalTabsLayout.collapsedWidth)
                    }
                    dragStartWidth = nil
                }
        )
    }

    private func toggleCollapsed() {
        if isCollapsed {
            setWidth(CGFloat(lastExpandedWidth))
        } else {
            lastExpandedWidth = Double(width)
            storedWidth = Double(VerticalTabsLayout.collapsedWidth)
        }
    }

    private func setWidth(_ proposedWidth: CGFloat) {
        let width = proposedWidth
            .clamped(to: VerticalTabsLayout.collapsedWidth...VerticalTabsLayout.maximumWidth)
        storedWidth = Double(width)

        if width >= VerticalTabsLayout.collapseSnapWidth {
            lastExpandedWidth = Double(width)
        }
    }
}

private struct VerticalTabsView: View {
    @ObservedObject var model: VerticalTabsModel
    let width: CGFloat
    let isCollapsed: Bool
    let toggleCollapsed: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(model.items) { item in
                        row(item)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 5)
            }
        }
        .frame(width: width)
        .background(.ultraThinMaterial)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("VerticalTabSidebar")
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button {
                toggleCollapsed()
            } label: {
                Image(systemName: isCollapsed ? "sidebar.left" : "sidebar.leading")
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(isCollapsed ? "Expand Tabs" : "Collapse Tabs")
            .accessibilityIdentifier("VerticalTabsToggle")

            if !isCollapsed {
                Spacer(minLength: 0)

                Button {
                    model.newTab()
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("New Tab")
                .accessibilityIdentifier("VerticalTabsNewTab")
            }
        }
        .padding(.horizontal, isCollapsed ? 11 : 10)
        .frame(height: 36)
    }

    private func row(_ item: VerticalTabItem) -> some View {
        HStack(spacing: 4) {
            Button {
                model.select(item)
            } label: {
                HStack(spacing: 7) {
                    Text("\(item.index)")
                        .font(.system(.body, design: .monospaced))
                        .frame(width: isCollapsed ? nil : 22, alignment: .trailing)

                    if !isCollapsed {
                        if let color = item.color.displayColor {
                            Circle()
                                .fill(Color(nsColor: color))
                                .frame(width: 7, height: 7)
                        }

                        Text(item.title)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isCollapsed ? item.fullTitle : "")
            .accessibilityLabel("Tab \(item.index), \(item.title)")
            .accessibilityValue(item.isSelected ? "Selected" : "")
            .accessibilityIdentifier("VerticalTab-\(item.index)")
            .onTapGesture(count: 2) {
                model.rename(item)
            }

            if !isCollapsed {
                Button {
                    model.close(item)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Close Tab")
                .accessibilityIdentifier("VerticalTabClose-\(item.index)")
            }
        }
        .padding(.horizontal, isCollapsed ? 0 : 7)
        .frame(maxWidth: .infinity, minHeight: VerticalTabsLayout.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(item.isSelected ? Color.accentColor.opacity(0.22) : Color.clear)
        )
        .contextMenu {
            Button("Rename Tab…") { model.rename(item) }
            Button("Close Tab") { model.close(item) }
        }
        .draggable(item.dragIdentifier)
        .dropDestination(for: String.self) { identifiers, _ in
            guard let identifier = identifiers.first else { return false }
            return model.move(dragIdentifier: identifier, to: item)
        }
    }
}
