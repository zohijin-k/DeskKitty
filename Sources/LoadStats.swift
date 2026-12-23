import Darwin
import Foundation

struct LoadStats {
    var cpu: Double?, memory: Double?, disk: Double?
    var pressure = RAMPressure.unknown
    var diskDue = Date.distantPast
    mutating func sample(_ load: Double?) {
        cpu = load.map { min(100, max(0, $0)) }
        pressure = RAMPressure.current()
        memory = nil
        var vm = vm_statistics64()
        var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &vm) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n)
            }
        }
        if kr == KERN_SUCCESS {
            let pages =
                Double(vm.internal_page_count) - Double(vm.purgeable_count) + Double(vm.wire_count)
                + Double(vm.compressor_page_count)
            memory = max(
                0,
                min(
                    100,
                    100 * pages * Double(vm_kernel_page_size) / Double(ProcessInfo.processInfo.physicalMemory)
                ))
        }
        if Date() >= diskDue {
            diskDue = Date().addingTimeInterval(60)
            let volume = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [
                .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey,
            ])
            if let total = volume?.volumeTotalCapacity, total > 0,
                let available = volume?.volumeAvailableCapacityForImportantUsage
                    ?? volume?.volumeAvailableCapacity.map(Int64.init)
            {
                disk = max(0, min(100, 100 * (1 - Double(available) / Double(total))))
            }
        }
    }
}

/// XNU exposes the current dispatch pressure level independently of RAM usage.
/// An unavailable reading must never appear as a green "Normal" indicator.
enum RAMPressure: String, CaseIterable {
    case normal = "Normal"
    case warning = "Warning"
    case critical = "Critical"
    case unknown = "Unavailable"

    init(level: UInt32) {
        switch DispatchSource.MemoryPressureEvent(rawValue: UInt(level)) {
        case .normal: self = .normal
        case .warning: self = .warning
        case .critical: self = .critical
        default: self = .unknown
        }
    }

    static func current() -> Self {
        var raw: UInt32 = 0
        var size = MemoryLayout.size(ofValue: raw)
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &raw, &size, nil, 0) == 0,
            size == MemoryLayout.size(ofValue: raw)
        else { return .unknown }
        return Self(level: raw)
    }
}

extension LoadStats {
    /// Swap is only needed when the user requests details, not on every repaint.
    static func swapUsed() -> UInt64? {
        var usage = xsw_usage()
        var size = MemoryLayout.size(ofValue: usage)
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0,
            size == MemoryLayout.size(ofValue: usage)
        else { return nil }
        return usage.xsu_used
    }

    func memoryDetails(total: UInt64 = ProcessInfo.processInfo.physicalMemory, swap: UInt64?)
        -> String
    {
        let gb = Double(total) / 1_073_741_824
        let usage =
            memory.map { String(format: "%.1f GB / %.0f GB", gb * $0 / 100, gb) } ?? "Unavailable"
        let swapText =
            swap.map { bytes -> String in
                let mb = Double(bytes) / 1_048_576
                if bytes == 0 { return "0 MB" }
                if mb < 1 { return "<1 MB" }
                if mb < 1024 { return String(format: "%.0f MB", mb) }
                return String(format: "%.1f GB", mb / 1024)
            } ?? "Unavailable"
        return "Memory Pressure   \(pressure.rawValue)\nMemory Used   \(usage)\nSwap Used   \(swapText)"
    }
}
