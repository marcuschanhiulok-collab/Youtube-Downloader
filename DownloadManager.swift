import Foundation
import AppKit

@MainActor
final class DownloadManager: ObservableObject {
    @Published var state: DownloadState = .idle
    @Published var progress: Double = 0.0
    @Published var speedText: String = ""
    @Published var etaText: String = ""
    @Published var logOutput: String = ""
    @Published var videoInfo: VideoInfo?
    @Published var recentDownloads: [DownloadRecord] = []

    @Published private(set) var ytDlpPath: String?
    @Published private(set) var ffmpegPath: String?

    private var activeProcess: Process?
    private var isCancelling = false
    private var lastCapturedFilePath: String?

    init() {
        refreshDependencies()
    }

    func refreshDependencies() {
        ytDlpPath = Self.findExecutable(named: "yt-dlp")
        ffmpegPath = Self.findExecutable(named: "ffmpeg")
    }

    var dependenciesReady: Bool {
        ytDlpPath != nil
    }

    private static func findExecutable(named name: String) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "\(home)/.local/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    private func buildEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPaths = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ]
        let existing = env["PATH"] ?? ""
        let combined = (extraPaths + (existing.isEmpty ? [] : [existing])).joined(separator: ":")
        env["PATH"] = combined
        return env
    }

    func fetchVideoInfo(urlString: String) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let ytDlp = ytDlpPath else {
            state = .failed("yt-dlp not found. Install via Homebrew: brew install yt-dlp")
            return
        }

        cancelCurrentTask()
        isCancelling = false
        state = .fetchingInfo
        videoInfo = nil
        appendLog("Fetching metadata for: \(trimmed)")

        let env = buildEnvironment()

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let process = Process()
                process.executableURL = URL(fileURLWithPath: ytDlp)
                process.arguments = [
                    "--dump-json",
                    "--no-playlist",
                    "--no-warnings",
                    trimmed
                ]
                process.environment = env

                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                Task { @MainActor [weak self] in
                    self?.activeProcess = process
                }

                do {
                    try process.run()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()

                    let errString = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                    Task { @MainActor [weak self] in
                        guard let self else {
                            continuation.resume()
                            return
                        }
                        self.activeProcess = nil

                        if self.isCancelling {
                            self.state = .cancelled
                            continuation.resume()
                            return
                        }

                        if process.terminationStatus == 0,
                           let json = try? JSONSerialization.jsonObject(with: outData) as? [String: Any] {
                            let title = (json["title"] as? String) ?? "Untitled Video"
                            let uploader = (json["uploader"] as? String) ?? (json["channel"] as? String) ?? "Unknown Channel"
                            let durationSec = (json["duration"] as? Double) ?? 0
                            let durationStr = Self.formatDuration(Int(durationSec))
                            let thumbStr = json["thumbnail"] as? String
                            let thumbURL = thumbStr.flatMap { URL(string: $0) }

                            self.videoInfo = VideoInfo(
                                title: title,
                                uploader: uploader,
                                durationString: durationStr,
                                thumbnailURL: thumbURL
                            )
                            self.state = .idle
                            self.appendLog("Loaded info: \(title) (\(durationStr))")
                        } else {
                            let msg = errString.isEmpty ? "Could not fetch video info (exit \(process.terminationStatus))." : errString
                            self.appendLog("Error: \(msg)")
                            self.state = .failed("Could not fetch video info")
                        }
                        continuation.resume()
                    }
                } catch {
                    Task { @MainActor [weak self] in
                        self?.activeProcess = nil
                        self?.state = .failed(error.localizedDescription)
                        self?.appendLog("Failed to launch yt-dlp: \(error.localizedDescription)")
                        continuation.resume()
                    }
                }
            }
        }
    }

    func startDownload(
        urlString: String,
        format: DownloadFormat,
        quality: VideoQuality,
        outputDirectory: URL,
        embedSubtitles: Bool,
        allowPlaylist: Bool
    ) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            state = .failed("Please enter a YouTube URL")
            return
        }
        guard let ytDlp = ytDlpPath else {
            state = .failed("yt-dlp not found. Install via Homebrew: brew install yt-dlp")
            return
        }

        cancelCurrentTask()
        isCancelling = false
        progress = 0.0
        speedText = ""
        etaText = ""
        lastCapturedFilePath = nil
        state = .downloading
        appendLog("Starting download: \(trimmed)")

        var args: [String] = [
            "--newline",
            "--progress",
            "--no-warnings",
            "--print", "after_move:filepath"
        ]

        if !allowPlaylist {
            args.append("--no-playlist")
        }

        if let ffmpeg = ffmpegPath {
            args.append(contentsOf: ["--ffmpeg-location", ffmpeg])
        }

        switch format {
        case .mp4:
            if let maxH = quality.maxHeight {
                args.append(contentsOf: [
                    "-f", "bestvideo[height<=\(maxH)][ext=mp4]+bestaudio[ext=m4a]/bestvideo[height<=\(maxH)]+bestaudio/best[height<=\(maxH)]/best"
                ])
            } else {
                args.append(contentsOf: [
                    "-f", "bestvideo[ext=mp4]+bestaudio[ext=m4a]/bestvideo+bestaudio/best"
                ])
            }
            args.append(contentsOf: ["--merge-output-format", "mp4"])

        case .bestVideo:
            if let maxH = quality.maxHeight {
                args.append(contentsOf: [
                    "-f", "bestvideo[height<=\(maxH)]+bestaudio/best[height<=\(maxH)]/best"
                ])
            } else {
                args.append(contentsOf: ["-f", "bestvideo+bestaudio/best"])
            }

        case .mp3:
            args.append(contentsOf: ["-x", "--audio-format", "mp3", "--audio-quality", "0"])

        case .m4a:
            args.append(contentsOf: ["-x", "--audio-format", "m4a", "--audio-quality", "0"])
        }

        if embedSubtitles && !format.isAudioOnly {
            args.append(contentsOf: ["--write-auto-subs", "--sub-langs", "en.*", "--embed-subs"])
        }

        let outputTemplate = outputDirectory.appendingPathComponent("%(title)s.%(ext)s").path
        args.append(contentsOf: ["-o", outputTemplate, trimmed])

        let env = buildEnvironment()
        let capturedTitle = videoInfo?.title
        let formatLabel = format.rawValue

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: ytDlp)
            process.arguments = args
            process.environment = env

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            Task { @MainActor [weak self] in
                self?.activeProcess = process
            }

            let outBuffer = LineAccumulator()
            let errBuffer = LineAccumulator()

            outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                if data.isEmpty { return }
                let lines = outBuffer.append(data)
                if !lines.isEmpty {
                    Task { @MainActor [weak self] in
                        for line in lines {
                            self?.processOutputLine(line)
                        }
                    }
                }
            }

            errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                if data.isEmpty { return }
                let lines = errBuffer.append(data)
                if !lines.isEmpty {
                    Task { @MainActor [weak self] in
                        for line in lines {
                            self?.appendLog(line)
                        }
                    }
                }
            }

            do {
                try process.run()
                process.waitUntilExit()

                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil

                let remainingOut = outBuffer.flush()
                let remainingErr = errBuffer.flush()

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    for line in remainingOut {
                        self.processOutputLine(line)
                    }
                    for line in remainingErr {
                        self.appendLog(line)
                    }

                    self.activeProcess = nil

                    if self.isCancelling {
                        self.state = .cancelled
                        self.appendLog("Download cancelled.")
                        return
                    }

                    if process.terminationStatus == 0 {
                        self.progress = 1.0
                        self.speedText = ""
                        self.etaText = ""
                        self.state = .completed
                        self.appendLog("Download completed successfully.")

                        if let path = self.lastCapturedFilePath {
                            let fileTitle = capturedTitle ?? URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
                            let record = DownloadRecord(
                                title: fileTitle,
                                format: formatLabel,
                                filePath: path,
                                date: Date()
                            )
                            self.recentDownloads.insert(record, at: 0)
                        }
                    } else {
                        self.state = .failed("yt-dlp exited with code \(process.terminationStatus)")
                        self.appendLog("Download failed with exit code \(process.terminationStatus).")
                    }
                }
            } catch {
                Task { @MainActor [weak self] in
                    self?.activeProcess = nil
                    self?.state = .failed(error.localizedDescription)
                    self?.appendLog("Failed to launch yt-dlp: \(error.localizedDescription)")
                }
            }
        }
    }

    func cancelCurrentTask() {
        guard let process = activeProcess, process.isRunning else { return }
        isCancelling = true
        process.terminate()
    }

    private func processOutputLine(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if trimmed.hasPrefix("/") && FileManager.default.fileExists(atPath: trimmed) {
            lastCapturedFilePath = trimmed
            appendLog("Saved: \(trimmed)")
            return
        }

        if trimmed.contains("[Merger]") || trimmed.contains("[ExtractAudio]") || trimmed.contains("[EmbedSubtitle]") {
            state = .processing
        }

        if trimmed.contains("[download]"), let parsed = Self.parseProgress(from: trimmed) {
            state = .downloading
            progress = parsed.fraction
            if let spd = parsed.speed { speedText = spd }
            if let eta = parsed.eta { etaText = eta }
            return
        }

        appendLog(trimmed)
    }

    private func appendLog(_ line: String) {
        if !logOutput.isEmpty {
            logOutput.append("\n")
        }
        logOutput.append(line)
    }

    private static func parseProgress(from line: String) -> (fraction: Double, speed: String?, eta: String?)? {
        guard let percentRange = line.range(of: #"(\d+(?:\.\d+)?)%"#, options: .regularExpression) else {
            return nil
        }
        let percentStr = line[percentRange].dropLast()
        guard let percent = Double(percentStr) else { return nil }

        var speed: String?
        if let speedRange = line.range(of: #"at\s+(\S+/s)"#, options: .regularExpression) {
            let match = String(line[speedRange])
            speed = match.replacingOccurrences(of: "at", with: "").trimmingCharacters(in: .whitespaces)
        }

        var eta: String?
        if let etaRange = line.range(of: #"ETA\s+(\S+)"#, options: .regularExpression) {
            let match = String(line[etaRange])
            eta = match.replacingOccurrences(of: "ETA", with: "").trimmingCharacters(in: .whitespaces)
        }

        return (min(max(percent / 100.0, 0.0), 1.0), speed, eta)
    }

    private static func formatDuration(_ seconds: Int) -> String {
        guard seconds > 0 else { return "Live / Unknown" }
        let hrs = seconds / 3600
        let mins = (seconds % 3600) / 60
        let secs = seconds % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }
}

private final class LineAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()

    func append(_ data: Data) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(data)
        var lines: [String] = []

        while let newlineIndex = buffer.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let lineData = buffer[..<newlineIndex]
            if let str = String(data: lineData, encoding: .utf8), !str.isEmpty {
                lines.append(str)
            }
            let nextIndex = buffer.index(after: newlineIndex)
            buffer.removeSubrange(..<nextIndex)
        }
        return lines
    }

    func flush() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        guard !buffer.isEmpty else { return [] }
        let str = String(data: buffer, encoding: .utf8) ?? ""
        buffer.removeAll()
        return str.isEmpty ? [] : [str]
    }
}
