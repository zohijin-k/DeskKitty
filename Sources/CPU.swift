import Cocoa

/// Mach counters accumulate since boot. Use wrapping subtraction across counter rollover.
/// The first sample provides a baseline, so the UI should show no value until the next tick.
struct CPU {
    private var last: [UInt32]?
    mutating func sample() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        let ticks = [t.0, t.1, t.2, t.3]
        defer { last = ticks }
        guard let prev = last else { return nil }
        let delta = zip(ticks, prev).map { Double($0 &- $1) }
        let total = delta.reduce(0, +)
        return total > 0 ? 100 * (1 - delta[2] / total) : nil
    }
}
