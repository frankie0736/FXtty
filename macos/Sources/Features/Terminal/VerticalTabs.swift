import AppKit
import Combine
import SwiftUI

enum VerticalTabsLayout {
    static let expandedWidth: CGFloat = 220
    static let collapsedWidth: CGFloat = 44
    static let rowHeight: CGFloat = 34
}

enum VerticalTabsPreferences {
    static let collapsedKey = AppIdentity.identifier("vertical-tabs.collapsed")

    static var isCollapsed: Bool {
        UserDefaults.ghostty.bool(forKey: collapsedKey)
    }
}

struct VerticalTabItem: Identifiable {
    let id: ObjectIdentifier
    let index: Int
    let title: String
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
    private var titleObservations: [NSKeyValueObservation] = []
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
        observeTitles(of: windows)
        let selectedWindow = window.tabGroup?.selectedWindow ?? window

        items = windows.enumerated().map { index, candidate in
            VerticalTabItem(
                id: ObjectIdentifier(candidate),
                index: index,
                title: candidate.title,
                isSelected: candidate === selectedWindow,
                color: (candidate as? TerminalWindow)?.tabColor ?? .none,
                window: Weak(candidate)
            )
        }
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

    private func observeTitles(of windows: [NSWindow]) {
        titleObservations.forEach { $0.invalidate() }
        titleObservations = windows.map { window in
            window.observe(\.title, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.refreshItemsOnly() }
            }
        }
    }

    private func refreshItemsOnly() {
        guard let window = controller?.window else { return }
        let windows = window.tabGroup?.windows ?? [window]
        let selectedWindow = window.tabGroup?.selectedWindow ?? window

        items = windows.enumerated().map { index, candidate in
            VerticalTabItem(
                id: ObjectIdentifier(candidate),
                index: index,
                title: candidate.title,
                isSelected: candidate === selectedWindow,
                color: (candidate as? TerminalWindow)?.tabColor ?? .none,
                window: Weak(candidate)
            )
        }
    }
}

struct VerticalTabsTerminalView<Content: View>: View {
    @ObservedObject var model: VerticalTabsModel
    let content: Content

    init(model: VerticalTabsModel, @ViewBuilder content: () -> Content) {
        self.model = model
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 0) {
            VerticalTabsView(model: model)
            Divider()
            content
        }
    }
}

private struct VerticalTabsView: View {
    @ObservedObject var model: VerticalTabsModel
    @AppStorage(
        VerticalTabsPreferences.collapsedKey,
        store: .ghostty
    ) private var isCollapsed = false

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
        .frame(width: isCollapsed ? VerticalTabsLayout.collapsedWidth : VerticalTabsLayout.expandedWidth)
        .background(.ultraThinMaterial)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("VerticalTabSidebar")
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button {
                isCollapsed.toggle()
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
            .help(isCollapsed ? item.title : "")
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
