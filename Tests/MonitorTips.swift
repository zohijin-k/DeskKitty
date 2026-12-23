import Cocoa

extension Insights {
    func checkMonitorTips() {
        guard testing else { return }
        let test = TileContent(4)
        test.stats.cpu = 24
        test.stats.disk = 40
        let widths: [CGFloat] = [162, 186, 308, 228]
        let heights: [CGFloat] = [106, 146, 106, 158]
        let image = bitmap(NSSize(width: widths.reduce(0, +), height: 166)) {
            color(0x3a414e).setFill()
            NSRect(x: 0, y: 0, width: widths.reduce(0, +), height: 166).fill()
            var x: CGFloat = 0
            for (i, level) in RAMPressure.allCases.enumerated() {
                test.frame.size = NSSize(width: widths[i], height: heights[i])
                test.installMonitorTips()
                test.stats.memory = [100.0, 72.0, 84.0, 5.0][i]
                test.stats.pressure = level
                let center = P(x: test.tileRect.midX, y: test.tileRect.midY)
                let top = P(x: center.x, y: test.tileRect.maxY - 8)
                let bottom = P(x: center.x, y: test.tileRect.minY + 8)
                precondition(test.memoryBand.contains(center))
                precondition(!test.memoryBand.contains(top) && !test.memoryBand.contains(bottom))
                let value = test.view(test, stringForToolTip: 0, point: center, userData: nil)
                precondition(value.contains(level.rawValue) && value.contains("Swap Used"))
                precondition(
                    test.view(test, stringForToolTip: 0, point: top, userData: nil) == "활성 상태 보기 열기")
                let ctx = NSGraphicsContext.current!.cgContext
                ctx.saveGState()
                ctx.translateBy(x: x, y: (166 - heights[i]) / 2)
                test.draw(test.bounds)
                ctx.restoreGState()
                x += widths[i]
            }
        }
        try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "memory-pressure.png"))
        print("PASS monitor tooltip regions and size variants")
    }
}
