import Cocoa

/// Runs one explicit submission in a local, non-interactive zsh process.
/// Drain the pipe even after the display limit so a verbose child cannot block on a full pipe.
final class CommandJob {
    let process = Process()
    private var fd: Int32 = -1
    private let marker = "__DK_" + UUID().uuidString + "__"
    private var timer: Timer?
    private var carry = Data()
    private var pending = Data()
    private var bytes = 0
    private let limit = 64 * 1024
    private var cancelled = false
    var output: ((String) -> Void)?
    var complete: ((Int32, URL?, Bool) -> Void)?
    func start(_ code: String, in directory: URL) throws {
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.currentDirectoryURL = directory
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        env["TERM"] = "dumb"
        env["NO_COLOR"] = "1"
        env["PWD"] = directory.path
        process.environment = env
        // Return only the resulting directory to the next command. No history or files on disk.
        process.arguments = ["-fc", "trap 'builtin print -rn -- \"\(marker)$PWD\"' EXIT\n" + code]
        process.standardInput = nil
        var pair = [Int32](repeating: 0, count: 2)
        guard Darwin.pipe(&pair) == 0 else { throw CocoaError(.fileReadUnknown) }
        fd = pair[0]
        let writer = FileHandle(fileDescriptor: pair[1], closeOnDealloc: true)
        defer { try? writer.close() }
        process.standardOutput = writer
        process.standardError = writer
        guard fcntl(fd, F_SETFL, O_NONBLOCK) != -1 else { throw CocoaError(.fileReadUnknown) }
        try process.run()
        let t = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in self?.drain() }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    /// A UTF-8 character can span two pipe reads, including a Korean syllable.
    private func emit(_ data: Data, final: Bool) {
        guard bytes <= limit else { return }
        carry.append(data)
        if !final, let i = carry.lastIndex(where: { $0 & 192 != 128 }), carry[i] >= 192 {
            let n = carry[i] >= 240 ? 4 : (carry[i] >= 224 ? 3 : 2)
            if carry.endIndex - i < n {
                let tail = Data(carry[i...])
                carry.removeSubrange(i...)
                send()
                carry = tail
                return
            }
        }
        send()
    }

    private func send() {
        if carry.isEmpty { return }
        var text = String(decoding: carry.prefix(limit - bytes), as: UTF8.self)
        bytes += carry.count
        carry.removeAll(keepingCapacity: true)
        text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if bytes > limit { text += "\n… 출력이 64 KB를 넘어 이후 내용은 생략했어요.\n" }
        output?(text)
    }

    private func drain() {
        let ended = !process.isRunning
        var buf = [UInt8](repeating: 0, count: 16384)
        var data = Data()
        for _ in 0..<64 {
            let n = Darwin.read(fd, &buf, 16384)
            if n <= 0 { break }
            data.append(contentsOf: buf.prefix(n))
        }
        // An EXIT marker may be split between timer ticks. Hold only a possible
        // prefix until the next read, then collect the directory up to process exit.
        pending.append(data)
        let token = Data(marker.utf8)
        if let range = pending.range(of: token) {
            emit(Data(pending[..<range.lowerBound]), final: true)
            pending = Data(pending[range.lowerBound...])
            if ended {
                let path = String(decoding: pending.dropFirst(token.count), as: UTF8.self)
                if path.hasPrefix("/") { lastDirectory = URL(fileURLWithPath: path, isDirectory: true) }
            } else if pending.count > 8192 {
                pending.removeAll()
            }
        } else {
            var keep = ended ? 0 : min(token.count - 1, pending.count)
            while keep > 0 && !pending.suffix(keep).elementsEqual(token.prefix(keep)) { keep -= 1 }
            emit(Data(pending.dropLast(keep)), final: ended)
            pending = Data(pending.suffix(keep))
        }
        guard ended else { return }
        timer?.invalidate()
        timer = nil
        Darwin.close(fd)
        fd = -1
        complete?(process.terminationStatus, lastDirectory, cancelled)
    }
    private var lastDirectory: URL?
    func stop() {
        guard process.isRunning else { return }
        cancelled = true
        let pid = process.processIdentifier
        if pid > 1 && getpgid(pid) == pid { Darwin.kill(-pid, SIGTERM) } else { process.terminate() }
    }
    deinit {
        timer?.invalidate()
        if fd >= 0 { Darwin.close(fd) }
    }
}
