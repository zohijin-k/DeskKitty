import Foundation

func testMemoryPressure() {
    precondition(RAMPressure(level: 1) == .normal && RAMPressure(level: 2) == .warning)
    precondition(RAMPressure(level: 4) == .critical && RAMPressure(level: 0) == .unknown)
    var test = LoadStats()
    test.memory = 71.875
    test.pressure = .warning
    let gb: UInt64 = 1 << 30
    let tip = test.memoryDetails(total: 16 * gb, swap: 0)
    precondition(tip.contains("11.5 GB / 16 GB") && tip.contains("0 MB"))
    precondition(test.memoryDetails(total: 16 * gb, swap: gb / 2).contains("512 MB"))
    precondition(test.memoryDetails(total: 16 * gb, swap: gb * 2).contains("2.0 GB"))
    precondition(test.memoryDetails(total: 16 * gb, swap: nil).hasSuffix("Unavailable"))
    precondition(tip.contains("Memory Pressure   Warning"))
    precondition(test.memoryDetails(total: 16 * gb, swap: 1).contains("<1 MB"))
    test.memory = nil
    precondition(test.memoryDetails(total: 16 * gb, swap: nil).contains("Memory Used   Unavailable"))
    print("PASS memory pressure states, RAM and swap units")
}
