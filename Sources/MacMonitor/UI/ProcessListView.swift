import AppKit
import Observation
import SwiftUI

/// 进程列表：同一 App 的进程合并显示，可点表头排序、可搜索
struct ProcessListView: View {
    let processes: [ProcessGroup]

    enum SortKey { case name, memory, cpu, power, pid }

    @State private var sortKey: SortKey = .memory
    @State private var ascending = false
    @State private var query = ""
    @State private var searching = false
    @State private var scrollState = ProcessScrollState()
    @FocusState private var searchFocused: Bool

    // 表头和行共用同一套列宽，保证右边缘对齐
    fileprivate static let memoryWidth: CGFloat = 100
    fileprivate static let cpuBarWidth: CGFloat = 90     // 横条单独一列，没有表头
    fileprivate static let cpuWidth: CGFloat = 70
    fileprivate static let powerWidth: CGFloat = 90
    fileprivate static let pidWidth: CGFloat = 80
    fileprivate static let trailingWidth: CGFloat = 36   // 放搜索 / 结束按钮
    fileprivate static let scrollbarWidth: CGFloat = 14  // 右侧常驻可拖动滚动条区域

    var body: some View {
        let rows = sorted(filtered)
        VStack(spacing: 0) {
            header(count: rows.count)
            Divider().overlay(Theme.cardStroke)
            if rows.isEmpty {
                Spacer()
                Text(query.isEmpty ? "正在读取进程…" : "没有匹配「\(query)」的进程")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
            } else if DebugSnapshot.isRendering {
                // 离屏截图不渲染 ScrollView 内容，直接平铺前几行
                VStack(spacing: 0) { ForEach(rows.prefix(8)) { ProcessRowView(process: $0) } }
                    .padding(.vertical, 4)
                    .padding(.trailing, Self.scrollbarWidth)
                Spacer(minLength: 0)
            } else {
                HStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { ProcessRowView(process: $0) }
                        }
                        .padding(.vertical, 4)
                        .background(ScrollViewObserver(state: scrollState))
                    }
                    // 隐藏系统默认滚动条（避免外接鼠标时抢占列宽导致表头错位），
                    // 改由右侧固定宽度的自定义滚动条统一渲染与拖动。
                    .scrollIndicators(.never)

                    ProcessScrollbar(state: scrollState)
                        .frame(width: Self.scrollbarWidth)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.cardStroke))
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    }

    // MARK: - 表头

    private func header(count: Int) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                sortButton("名称 (\(count))", key: .name, alignment: .leading)
                if searching {
                    TextField("搜索进程", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .frame(width: 180)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 6))
                        .focused($searchFocused)
                        .onExitCommand { closeSearch() }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            sortButton("内存", key: .memory).frame(width: Self.memoryWidth)
            Color.clear.frame(width: Self.cpuBarWidth, height: 1)
            sortButton("% CPU", key: .cpu).frame(width: Self.cpuWidth)
            sortButton("功耗 (W)", key: .power).frame(width: Self.powerWidth)
            sortButton("PID", key: .pid).frame(width: Self.pidWidth)
            Button {
                searching ? closeSearch() : openSearch()
            } label: {
                Image(systemName: searching ? "xmark.circle.fill" : "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(searching ? Theme.textSecondary : Theme.textTertiary)
                    .frame(width: Self.trailingWidth)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(searching ? "关闭搜索" : "搜索进程")
        }
        .padding(.leading, 20)
        .padding(.trailing, 4 + Self.scrollbarWidth)
        .frame(height: 38)
    }

    private func sortButton(_ title: String, key: SortKey, alignment: Alignment = .trailing) -> some View {
        Button {
            if sortKey == key {
                ascending.toggle()
            } else {
                sortKey = key
                // 名称默认 A→Z，数值默认从大到小
                ascending = key == .name
            }
        } label: {
            // 排序箭头用 overlay 挂在文字外侧，不占宽度，文字边缘才能和数据对齐。
            // 右对齐的列箭头放左边，避免挤到相邻列。
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(sortKey == key ? Theme.textSecondary : Theme.textTertiary)
                .overlay(alignment: alignment == .leading ? .trailing : .leading) {
                    if sortKey == key {
                        Image(systemName: ascending ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                            .offset(x: alignment == .leading ? 11 : -11)
                    }
                }
                .frame(maxWidth: .infinity, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openSearch() {
        searching = true
        searchFocused = true
    }

    private func closeSearch() {
        searching = false
        query = ""
    }

    // MARK: - 数据

    private var filtered: [ProcessGroup] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return processes }
        return processes.filter { $0.name.localizedCaseInsensitiveContains(q) || "\($0.id)" == q }
    }

    private func sorted(_ list: [ProcessGroup]) -> [ProcessGroup] {
        list.sorted { a, b in
            let result: Bool
            switch sortKey {
            case .name: result = a.name.localizedStandardCompare(b.name) == .orderedAscending
            case .memory: result = a.memory < b.memory
            case .cpu: result = a.cpu < b.cpu
            case .power: result = a.power < b.power
            case .pid: result = a.id < b.id
            }
            return ascending ? result : !result
        }
    }
}

/// 单行进程视图：独立维护悬停状态，避免鼠标移动触发整个列表重排重绘
private struct ProcessRowView: View {
    let process: ProcessGroup
    @State private var isHovered = false

    var body: some View {
        let p = process
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                ProcessIcon(bundlePath: p.bundlePath)
                Text(p.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if p.processCount > 1 {
                    Text("\(p.processCount) 个进程")
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(Format.processMemory(p.memory))
                .frame(width: ProcessListView.memoryWidth, alignment: .trailing)

            CPUBar(value: p.cpu)
                .frame(width: ProcessListView.cpuBarWidth, alignment: .trailing)

            Text(String(format: "%.1f", p.cpu))
                .foregroundStyle(p.cpu >= 50 ? Theme.coral : Theme.textPrimary)
                .frame(width: ProcessListView.cpuWidth, alignment: .trailing)

            Text(String(format: "%.2f", p.power))
                .frame(width: ProcessListView.powerWidth, alignment: .trailing)

            Text(verbatim: String(p.id))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: ProcessListView.pidWidth, alignment: .trailing)

            // 悬停时显示结束按钮，平时空着保持和表头对齐
            Group {
                if isHovered, p.isTerminable {
                    Button { ProcessTerminator.confirmAndTerminate(p) } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textTertiary)
                            .frame(width: ProcessListView.trailingWidth, height: 34)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("结束进程")
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .frame(width: ProcessListView.trailingWidth)
        }
        .font(.system(size: 12).monospacedDigit())
        .foregroundStyle(Theme.textSecondary)
        .padding(.leading, 20)
        .padding(.trailing, 4)
        .frame(height: 34)
        .background(isHovered ? Theme.rowHover : .clear)
        .overlay(alignment: .leading) {
            if isHovered {
                RoundedRectangle(cornerRadius: 1.5).fill(Theme.coral).frame(width: 3, height: 18).padding(.leading, 8)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("结束进程…") { ProcessTerminator.confirmAndTerminate(p) }
                .disabled(!p.isTerminable)
            Divider()
            if let path = p.bundlePath ?? p.executablePath {
                Button("在访达中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
            Button("拷贝 PID") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("\(p.id)", forType: .string)
            }
            Button("拷贝名称") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(p.name, forType: .string)
            }
        }
    }
}

/// CPU 占用横条，100% 对应满格（多核超过 100% 时封顶）
private struct CPUBar: View {
    let value: Double

    var body: some View {
        let fraction = min(value / 100, 1)
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.track)
            if fraction > 0.005 {
                Capsule()
                    .fill(value >= 50 ? Theme.coral : value >= 20 ? Theme.gold : Theme.textSecondary.opacity(0.6))
                    .frame(width: max(3, 60 * fraction))
            }
        }
        .frame(width: 60, height: 5)
    }
}

/// 进程图标，按 .app 路径缓存
private struct ProcessIcon: View {
    let bundlePath: String?

    var body: some View {
        Group {
            if let image = IconCache.icon(for: bundlePath) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Image(systemName: "terminal")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 20, height: 20)
                    .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 5))
            }
        }
        .frame(width: 20, height: 20)
    }
}

@MainActor
private enum IconCache {
    private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 256
        return c
    }()

    static func icon(for path: String?) -> NSImage? {
        guard let path else { return nil }
        let key = path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 40, height: 40)
        cache.setObject(image, forKey: key)
        return image
    }
}

// MARK: - 右侧可拖动滚动条

/// 监听并控制 SwiftUI ScrollView 底层 NSScrollView 的滚动状态。
/// 只由右侧滚动条读取，不触发进程列表行重绘。
@MainActor
@Observable
private final class ProcessScrollState {
    private(set) var contentHeight: CGFloat = 0
    private(set) var viewportHeight: CGFloat = 0
    private(set) var offsetFromTop: CGFloat = 0

    @ObservationIgnored private weak var scrollView: NSScrollView?
    @ObservationIgnored private weak var observedDocumentView: NSView?
    @ObservationIgnored nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    deinit {
        for token in observers { NotificationCenter.default.removeObserver(token) }
    }

    var canScroll: Bool { contentHeight > viewportHeight + 1 }
    var maxOffset: CGFloat { max(0, contentHeight - viewportHeight) }
    var progress: CGFloat { maxOffset > 0 ? min(max(offsetFromTop / maxOffset, 0), 1) : 0 }

    func attach(to scrollView: NSScrollView) {
        let docView = scrollView.documentView
        if self.scrollView === scrollView && self.observedDocumentView === docView {
            sync()
            return
        }
        detach()
        self.scrollView = scrollView
        self.observedDocumentView = docView

        let clipView = scrollView.contentView
        clipView.postsBoundsChangedNotifications = true
        clipView.postsFrameChangedNotifications = true
        docView?.postsFrameChangedNotifications = true

        let center = NotificationCenter.default
        let handle: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
        observers.append(center.addObserver(forName: NSView.boundsDidChangeNotification, object: clipView, queue: .main, using: handle))
        observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: clipView, queue: .main, using: handle))
        if let docView {
            observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: docView, queue: .main, using: handle))
        }
        sync()
    }

    func sync() {
        guard let scrollView else { return }
        if scrollView.documentView !== observedDocumentView {
            attach(to: scrollView)
            return
        }
        guard let docView = scrollView.documentView else { return }
        let clipBounds = scrollView.contentView.bounds
        let viewport = clipBounds.height
        let content = docView.frame.height
        let maxOff = max(0, content - viewport)
        let top = docView.isFlipped ? clipBounds.origin.y : (maxOff - clipBounds.origin.y)

        if abs(contentHeight - content) > 0.5 { contentHeight = content }
        if abs(viewportHeight - viewport) > 0.5 { viewportHeight = viewport }
        if abs(offsetFromTop - top) > 0.5 { offsetFromTop = top }
    }

    func scrollTo(progress: CGFloat) {
        guard let scrollView, let docView = scrollView.documentView else { return }
        let clipView = scrollView.contentView
        let maxOff = max(0, docView.frame.height - clipView.bounds.height)
        let clamped = min(max(progress, 0), 1)
        let targetY = docView.isFlipped ? clamped * maxOff : (1 - clamped) * maxOff
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: targetY))
        scrollView.reflectScrolledClipView(clipView)
        offsetFromTop = clamped * maxOff
    }

    func detach(ifMatching target: NSScrollView? = nil) {
        if let target, scrollView !== target { return }
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers.removeAll()
        scrollView = nil
        observedDocumentView = nil
    }
}

/// 挂在 ScrollView 内容背景里，通过 enclosingScrollView 拿到对应的 NSScrollView
private struct ScrollViewObserver: NSViewRepresentable {
    let state: ProcessScrollState

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.onResolve = { [weak state] scrollView in
            state?.attach(to: scrollView)
        }
        view.onDetach = { [weak state] scrollView in
            state?.detach(ifMatching: scrollView)
        }
        return view
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        nsView.resolveIfPossible()
    }

    static func dismantleNSView(_ nsView: ObserverView, coordinator: ()) {
        nsView.onDetach?(nsView.lastScrollView)
    }

    final class ObserverView: NSView {
        var onResolve: ((NSScrollView) -> Void)?
        var onDetach: ((NSScrollView?) -> Void)?
        weak var lastScrollView: NSScrollView?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            resolveIfPossible()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            resolveIfPossible()
            DispatchQueue.main.async { [weak self] in self?.resolveIfPossible() }
        }

        override func layout() {
            super.layout()
            resolveIfPossible()
        }

        func resolveIfPossible() {
            if let sv = enclosingScrollView {
                lastScrollView = sv
                onResolve?(sv)
            }
        }
    }
}

/// 进程列表右侧的常驻垂直滚动条，支持直接拖动滑块与点击轨道跳转
private struct ProcessScrollbar: View {
    let state: ProcessScrollState

    @State private var isHovering = false
    @State private var dragAnchor: CGFloat?

    private let inset: CGFloat = 6

    private var isDragging: Bool { dragAnchor != nil }
    private var isActive: Bool { isHovering || isDragging }

    var body: some View {
        GeometryReader { geo in
            let trackHeight = max(0, geo.size.height - inset * 2)
            if state.canScroll, trackHeight > 0 {
                let ratio = min(max(state.viewportHeight / state.contentHeight, 0), 1)
                let thumbHeight = min(trackHeight, max(32, trackHeight * ratio))
                let travel = max(0, trackHeight - thumbHeight)
                let thumbTop = travel * state.progress

                ZStack(alignment: .top) {
                    // 轨道
                    Capsule()
                        .fill(isActive ? Theme.scrollbarTrackActive : Theme.scrollbarTrack)
                        .frame(width: isActive ? 6 : 4, height: trackHeight)
                        .padding(.top, inset)

                    // 滑块
                    Capsule()
                        .fill(isDragging ? Theme.gold : isHovering ? Theme.gold.opacity(0.78) : Theme.textSecondary.opacity(0.45))
                        .frame(width: isActive ? 7 : 5, height: thumbHeight)
                        .offset(y: inset + thumbTop)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.14), value: isActive)
                .onHover { isHovering = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in
                            if dragAnchor == nil {
                                let startY = value.startLocation.y - inset
                                if (thumbTop...(thumbTop + thumbHeight)).contains(startY) {
                                    dragAnchor = startY - thumbTop
                                } else {
                                    dragAnchor = thumbHeight / 2
                                }
                            }
                            let desiredTop = (value.location.y - inset) - (dragAnchor ?? thumbHeight / 2)
                            let newProgress = travel > 0 ? min(max(desiredTop / travel, 0), 1) : 0
                            state.scrollTo(progress: newProgress)
                        }
                        .onEnded { _ in
                            dragAnchor = nil
                        }
                )
            }
        }
    }
}
