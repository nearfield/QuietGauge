import Foundation

// A plain executable, so the tests run with Command Line Tools alone.
var failures = 0
func expect<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
    if actual == expected { print("ok    \(name)") }
    else { failures += 1; print("FAIL  \(name): got \(actual), expected \(expected)") }
}

expect(percent(nil), "—", "missing value shows a dash")
expect(percent(0.734), "73%", "percent rounds down")
expect(percent(0.736), "74%", "percent rounds up")

expect(gaugeLevel(nil), -1, "missing value has its own gauge level")
expect(gaugeLevel(0), 0, "empty gauge")
expect(gaugeLevel(1), 32, "full gauge")

// Ticks are ordered user, system, idle, nice.
expect(cpuUsage(now: [20, 5, 175, 0], previous: [0, 0, 100, 0]), 0.25, "CPU uses the change in ticks")
expect(cpuUsage(now: [5, 5, 5, 5], previous: [5, 5, 5, 5]), nil, "CPU without elapsed ticks is missing")
expect(cpuUsage(now: [9, 0, 10, 0], previous: [UInt32.max, 0, 0, 0]), 0.5, "CPU survives counter wraparound")

expect(gpuUsage(["Device Utilization %": 44, "Renderer Utilization %": 90]), 0.44, "GPU prefers the overall figure")
expect(gpuUsage(["Device Utilization %": 0, "Renderer Utilization %": 90]), 0, "GPU keeps a reported zero")
expect(gpuUsage(["Renderer Utilization %": 30, "Tiler Utilization %": 50]), 0.5, "GPU falls back to the busier stage")
expect(gpuUsage(["Tiler Utilization %": 20]), 0.2, "GPU falls back to a single stage")
expect(gpuUsage(["Device Utilization %": 130]), 1, "GPU is capped at 100%")
expect(gpuUsage([:]), nil, "GPU without statistics is missing")

expect(Pressure(rawValue: 4)?.label, "Critical", "pressure level 4 is critical")
expect(Pressure(rawValue: 3), nil, "unlisted pressure level is rejected")

let memory = Reader().memory() ?? -1
expect(memory > 0 && memory <= 1, true, "live memory reading is in range")

print(failures == 0 ? "All tests passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
