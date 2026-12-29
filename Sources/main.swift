import AppKit
import SwiftUI
import IOKit
import ServiceManagement

func percent(_ value: Double?) -> String {
    guard let value else { return "—" }
    return "\(Int((100 * value).rounded()))%"
}

final class Reader {
    private var previous: [UInt32]?
    private var gpu: io_service_t = 0
    private let host = mach_host_self()
    deinit {
        if gpu != 0 { IOObjectRelease(gpu) }
        mach_port_deallocate(mach_task_self_, host)
    }
    func processor() -> Double? {
        var info = host_cpu_load_info()
        var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
        let result = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        let now = [t.0,t.1,t.2,t.3]
        defer { previous = now }
        guard let previous else { return nil }
        let delta = zip(now, previous).map { Double($0 &- $1) }
        let total = delta.reduce(0,+)
        return total > 0 ? 1 - delta[Int(CPU_STATE_IDLE)] / total : nil
    }
    func graphics() -> Double? {
        if gpu == 0 {
            gpu = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        }
        guard gpu != 0 else { return nil }
        guard let stats = IORegistryEntryCreateCFProperty(gpu, "PerformanceStatistics" as CFString, nil, 0)?.takeRetainedValue() as? NSDictionary,
              let number = stats["Device Utilization %"] as? NSNumber else {
            IOObjectRelease(gpu)
            gpu = 0
            return nil
        }
        return min(1,max(0,number.doubleValue / 100))
    }
    func memory() -> Double? {
        var vm = vm_statistics64()
        var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
        let result = withUnsafeMutablePointer(to: &vm) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &n)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = Double(vm.internal_page_count) - Double(vm.purgeable_count)
            + Double(vm.wire_count) + Double(vm.compressor_page_count)
        return min(1,max(0,pages * Double(vm_kernel_page_size) / Double(ProcessInfo.processInfo.physicalMemory)))
    }
    func sample() -> [Double?] { [processor(), graphics(), memory()] }
}

func glyph(_ levels: [Int]) -> NSImage {
    let img = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
        for (i, level) in levels.enumerated() {
            let box = NSRect(x: 1 + 7*i, y: 1, width: 4, height: 16)
            let path = NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2)
            NSColor.black.withAlphaComponent(0.19).setFill()
            path.fill()
            NSColor.black.setFill()
            if level < 0 {
                NSRect(x: box.minX, y: 8, width: 4, height: 2).fill()
            } else if level > 0 {
                let h = CGFloat(level) / 2
                NSBezierPath(roundedRect: NSRect(x: box.minX, y: 1, width: 4, height: h),
                             xRadius: min(2,h/2), yRadius: min(2,h/2)).fill()
            }
        }
        return true
    }
    img.isTemplate = true
    return img
}
enum Pressure: Int {
    case unknown = 0, normal = 1, warning = 2, critical = 4
    static func read() -> Pressure {
        var level: Int32 = 0
        var size = MemoryLayout.size(ofValue: level)
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .unknown }
        return Pressure(rawValue: Int(level)) ?? .unknown
    }
    var label: String {
        switch self {
        case .normal: "Normal"
        case .warning: "Warning"
        case .critical: "Critical"
        case .unknown: "Unavailable"
        }
    }
    var color: Color {
        switch self {
        case .warning: .orange
        case .critical: .red
        default: .secondary
        }
    }
}

final class Model: ObservableObject {
    @Published var values: [Double?] = [nil,nil,nil]
    @Published var pressure = Pressure.unknown
    @Published var login = false
    @Published var failure = false
}

struct Panel: View {
    @ObservedObject var model: Model
    @Environment(\.colorSchemeContrast) var contrast
    let names = ["CPU","GPU","Memory"]
    private func changeLogin(_ on: Bool) {
        model.failure = false
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { model.failure = true }
        model.login = SMAppService.mainApp.status == .enabled
        if on != model.login { model.failure = true }
    }
    func openMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSApp.windows.compactMap { $0 as? StatusPanel }.forEach { $0.orderOut(nil) }
        NSWorkspace.shared.open(url)
    }
    var body: some View {
        VStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { i in
                let value = model.values[i]
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text(names[i])
                        if i == 2, let value {
                            let total = Double(ProcessInfo.processInfo.physicalMemory) / 1073741824
                            Text(String(format: "%.1f of %.0f GB", value*total, total))
                                .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        Text(percent(value)).monospacedDigit().fontWeight(.medium)
                    }.accessibilityElement(children: .combine)
                    GeometryReader { geo in
                        Capsule().fill(.primary.opacity(contrast == .increased ? 0.25 : 0.12))
                            .overlay(alignment: .leading) {
                                Capsule().fill(.primary.opacity(contrast == .increased ? 1 : 0.72))
                                    .frame(width: geo.size.width * (value ?? 0))
                            }
                    }.frame(height: 4).accessibilityHidden(true)
                    if i == 2 {
                        HStack {
                            Text("Memory Pressure").foregroundStyle(.secondary)
                            Spacer()
                            Text(model.pressure.label).foregroundStyle(model.pressure.color)
                        }.font(.system(size: 11)).accessibilityElement(children: .combine)
                    }
                }
            }
            Divider()
            HStack {
                Button("Open Activity Monitor", action: openMonitor)
                    .buttonStyle(.plain).font(.system(size: 12))
                Spacer()
                Menu {
                    Toggle("Open at Login", isOn: Binding(get: { model.login }, set: changeLogin))
                    Divider()
                    Button("Quit QuietGauge") { NSApp.terminate(nil) }.keyboardShortcut("q")
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 15)).frame(width: 22,height: 22)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("More").help("More")
            }
        }.font(.body).padding(.horizontal,16).padding(.vertical,14).frame(width:276)
        .alert("Check Login Items", isPresented: $model.failure) {
            Button("Open System Settings") { SMAppService.openSystemSettingsLoginItems() }
            Button("Cancel",role:.cancel) {}
        }
    }
}

// Keep the pointer and the glass surface in the same coordinate system.
struct Bubble: Shape {
    var tip: CGFloat
    func path(in rect: CGRect) -> Path {
        let x = max(28, min(rect.width - 28, tip))
        var p = Path(roundedRect: CGRect(x: 0, y: 10, width: rect.width, height: rect.height - 10),
                     cornerRadius: 18, style: .continuous)
        p.move(to: CGPoint(x: x - 16, y: 10))
        p.addCurve(to: CGPoint(x: x, y: 0), control1: CGPoint(x: x - 8, y: 10), control2: CGPoint(x: x - 5, y: 0))
        p.addCurve(to: CGPoint(x: x + 16, y: 10), control1: CGPoint(x: x + 5, y: 0), control2: CGPoint(x: x + 8, y: 10))
        p.closeSubpath()
        return p
    }
}

final class StatusPanel: NSPanel {
    weak var statusButton: NSStatusBarButton?
    override func orderOut(_ sender: Any?) {
        statusButton?.highlight(false)
        super.orderOut(sender)
    }
    // The transparent shadow margin is outside the panel.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown,
           let view = contentView, !contentLayout.contains(view.convert(event.locationInWindow, from: nil)) {
            orderOut(nil)
            return
        }
        super.sendEvent(event)
    }
    var contentLayout = NSRect.zero
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
    override func resignKey() {
        super.resignKey()
        orderOut(nil)
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    let reader = Reader()
    let model = Model()
    var last: [Int] = []
    var timer: Timer?
    lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    lazy var panel: StatusPanel = {
        let p = StatusPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.level = .popUpMenu
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        p.isMovable = false
        p.animationBehavior = .none
        return p
    }()
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(togglePanel)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            center.addObserver(self, selector: #selector(stop), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(self, selector: #selector(start), name: name, object: nil)
        }
        start()
    }
    @objc func stop() {
        timer?.invalidate()
        timer = nil
    }
    @objc func start() {
        guard timer == nil else { return }
        _ = reader.processor()
        let t = Timer(timeInterval: 3, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        t.fireDate = Date(timeIntervalSinceNow: 0.35)
        t.tolerance = 0.35
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    @objc func refresh() {
        let values = reader.sample()
        model.values = values
        let pressure = Pressure.read()
        if model.pressure != pressure { model.pressure = pressure }
        let levels = values.map { v in v.map { Int(($0 * 32).rounded()) } ?? -1 }
        if levels != last {
            item.button?.image = glyph(levels)
            last = levels
        }
        let label = zip(["CPU","GPU","Memory"],values).map { $0 + " " + percent($1) }.joined(separator: "   ") + "   Memory Pressure " + pressure.label
        item.button?.toolTip = label
        item.button?.setAccessibilityLabel(label)
    }
    @objc func togglePanel() {
        if panel.isVisible {
            panel.orderOut(nil)
            return
        }
        guard let button = item.button, let bar = button.window, let screen = bar.screen else { return }
        model.login = SMAppService.mainApp.status == .enabled
        model.failure = false
        let icon = bar.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame
        let width: CGFloat = 276
        let x = min(max(icon.midX - width / 2, visible.minX + 6), visible.maxX - width - 6)
        let top = min(visible.maxY + 4, icon.minY)
        // Keep the glass backdrop inside its outline. WindowServer otherwise
        // shadows the whole rectangular backing surface on some desktops.
        let outline = Bubble(tip: icon.midX - x)
        let inset: CGFloat = 20
        let root = Panel(model: model).padding(.top, 10)
            // Keep live gauges outside the glass and shadow compositing group.
            .background {
                Color.clear
                    .glassEffect(.regular, in: outline)
                    .clipShape(outline)
                    .shadow(color: .black.opacity(0.18), radius: 7, y: 4)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, inset)
            .padding(.bottom, inset + 4)
        let host = NSHostingController(rootView: root)
        panel.contentViewController = host
        let size = host.view.fittingSize
        panel.setFrame(NSRect(x: x - inset, y: top - size.height, width: size.width, height: size.height), display: true)
        panel.contentLayout = NSRect(x: inset, y: host.view.isFlipped ? 0 : inset + 4,
                                     width: width, height: size.height - inset - 4)
        panel.statusButton = button
        panel.makeKeyAndOrderFront(nil)
        button.highlight(true)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { togglePanel() }
        return true
    }
}
if CommandLine.arguments.contains("--check") {
    let r = Reader()
    _ = r.sample()
    Thread.sleep(forTimeInterval: 1)
    print(r.sample().map(percent), Pressure.read().label)
} else {
    MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = Delegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
    }
}
