import Foundation
import IOKit

func percent(_ value: Double?) -> String {
    guard let value else { return "—" }
    return "\(Int((100 * value).rounded()))%"
}

func gaugeLevel(_ value: Double?) -> Int {
    guard let value else { return -1 }
    return Int((value * 32).rounded())
}

// Tick counters are 32-bit and wrap, so subtract with overflow.
func cpuUsage(now: [UInt32], previous: [UInt32]) -> Double? {
    let delta = zip(now, previous).map { Double($0 &- $1) }
    let total = delta.reduce(0,+)
    return total > 0 ? 1 - delta[Int(CPU_STATE_IDLE)] / total : nil
}

// Drivers do not all report the overall figure. The busier of the
// renderer and tiler is the closest substitute.
func gpuUsage(_ stats: [String: Any]) -> Double? {
    func read(_ key: String) -> Double? { (stats[key] as? NSNumber)?.doubleValue }
    let value = read("Device Utilization %")
        ?? [read("Renderer Utilization %"), read("Tiler Utilization %")].compactMap { $0 }.max()
    return value.map { min(1,max(0,$0 / 100)) }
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
        return cpuUsage(now: now, previous: previous)
    }
    func graphics() -> Double? {
        if gpu != 0 {
            if let value = utilization(of: gpu) { return value }
            IOObjectRelease(gpu)
            gpu = 0
        }
        // Some Macs register several accelerators. Keep the first that reports a value.
        var services: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &services) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(services) }
        while case let service = IOIteratorNext(services), service != 0 {
            if let value = utilization(of: service) {
                gpu = service
                return value
            }
            IOObjectRelease(service)
        }
        return nil
    }
    private func utilization(of service: io_service_t) -> Double? {
        let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, nil, 0)?.takeRetainedValue()
        return gpuUsage(stats as? [String: Any] ?? [:])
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
}
