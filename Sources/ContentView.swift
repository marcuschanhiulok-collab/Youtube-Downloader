import SwiftUI
import AppKit
import AVKit
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var manager = DownloadManager()

    @State private var urlString: String = ""
    @State private var selectedFormat: DownloadFormat = .mp4
    @State private var selectedQuality: VideoQuality = .p1080
    @State private var outputDirectory: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    @State private var embedSubtitles: Bool = false
    @State private var allowPlaylist: Bool = false
    @State private var showLogs: Bool = false
    @State private var player: AVPlayer?
    @State private var playingTitle: String = ""
    @State private var playingURL: URL?
    @State private var isPortraitVideo: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection

                if !manager.dependenciesReady {
                    missingDependencyBanner
                }

                urlSection

                if let info = manager.videoInfo {
                    videoPreviewCard(info)
                }

                optionsSection

                progressAndActionSection

                if showLogs {
                    logSection
                }

                if !manager.recentDownloads.isEmpty {
                    recentDownloadsSection
                }

                videoPlayerSection
            }
            .padding(20)
        }
        .frame(minWidth: 640, minHeight: 560)
        .onChange(of: manager.recentDownloads) { newDownloads in
            if let latest = newDownloads.first {
                let url = URL(fileURLWithPath: latest.filePath)
                if FileManager.default.fileExists(atPath: url.path) {
                    loadMedia(url: url, title: latest.title, autoPlay: false)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header
    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color.red, Color(red: 0.8, green: 0.1, blue: 0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 44, height: 44)
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("YouTube Downloader")
                    .font(.title2.bold())
                Text("Download videos and audio using yt-dlp & ffmpeg")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(manager.dependenciesReady ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(manager.dependenciesReady ? "yt-dlp Ready" : "yt-dlp Missing")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(Capsule())
        }
    }

    // MARK: - Missing Dependency Banner
    private var missingDependencyBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("yt-dlp was not found on this Mac")
                    .font(.subheadline.weight(.semibold))
                Text("Install it with Homebrew: brew install yt-dlp ffmpeg")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Copy Command") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("brew install yt-dlp ffmpeg", forType: .string)
            }
            Button("Recheck") {
                manager.refreshDependencies()
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - URL Input
    private var urlSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Video URL")
                .font(.headline)

            HStack(spacing: 8) {
                TextField("https://www.youtube.com/watch?v=...", text: $urlString)
                    .textFieldStyle(.roundedBorder)
                    .disabled(manager.state.isActive)
                    .onSubmit {
                        Task { await manager.fetchVideoInfo(urlString: urlString) }
                    }

                Button {
                    if let pasted = NSPasteboard.general.string(forType: .string) {
                        urlString = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .disabled(manager.state.isActive)

                if !urlString.isEmpty {
                    Button {
                        urlString = ""
                        manager.videoInfo = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.state.isActive)
                }

                Button("Fetch Info") {
                    Task { await manager.fetchVideoInfo(urlString: urlString) }
                }
                .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.state.isActive)
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Video Preview Card
    private func videoPreviewCard(_ info: VideoInfo) -> some View {
        HStack(spacing: 14) {
            AsyncImage(url: info.thumbnailURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                case .failure:
                    thumbnailPlaceholder
                case .empty:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                @unknown default:
                    thumbnailPlaceholder
                }
            }
            .frame(width: 144, height: 81)
            .background(Color.black.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(info.title)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 12) {
                    Label(info.uploader, systemImage: "person.circle")
                    Label(info.durationString, systemImage: "clock")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var thumbnailPlaceholder: some View {
        ZStack {
            Color.secondary.opacity(0.15)
            Image(systemName: "play.rectangle.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Options
    private var optionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Download Options")
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Format")
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $selectedFormat) {
                        ForEach(DownloadFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 220)
                    .disabled(manager.state.isActive)
                }

                GridRow {
                    Text("Quality")
                        .foregroundStyle(.secondary)
                    Picker("", selection: $selectedQuality) {
                        ForEach(VideoQuality.allCases) { quality in
                            Text(quality.rawValue).tag(quality)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 220)
                    .disabled(selectedFormat.isAudioOnly || manager.state.isActive)
                }

                GridRow {
                    Text("Save To")
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Text(outputDirectory.path)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color(nsColor: .textBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                        Button("Choose...") {
                            chooseOutputDirectory()
                        }
                        .disabled(manager.state.isActive)

                        Button {
                            NSWorkspace.shared.open(outputDirectory)
                        } label: {
                            Image(systemName: "folder")
                        }
                        .help("Open output folder in Finder")
                    }
                }
            }

            Divider()

            HStack(spacing: 20) {
                Toggle("Embed English Subtitles", isOn: $embedSubtitles)
                    .disabled(selectedFormat.isAudioOnly || manager.state.isActive)
                Toggle("Download Full Playlist", isOn: $allowPlaylist)
                    .disabled(manager.state.isActive)
            }
            .font(.subheadline)
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Progress & Action
    private var progressAndActionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.state.label)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(statusColor)

                    if manager.state == .downloading {
                        HStack(spacing: 12) {
                            Text("\(Int(manager.progress * 100))%")
                            if !manager.speedText.isEmpty {
                                Text("Speed: \(manager.speedText)")
                            }
                            if !manager.etaText.isEmpty {
                                Text("ETA: \(manager.etaText)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button(showLogs ? "Hide Logs" : "Show Logs") {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showLogs.toggle()
                    }
                }
                .buttonStyle(.borderless)

                if manager.state.isActive {
                    Button("Cancel", role: .destructive) {
                        manager.cancelCurrentTask()
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        manager.startDownload(
                            urlString: urlString,
                            format: selectedFormat,
                            quality: selectedQuality,
                            outputDirectory: outputDirectory,
                            embedSubtitles: embedSubtitles,
                            allowPlaylist: allowPlaylist
                        )
                    } label: {
                        Label("Download", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !manager.dependenciesReady)
                }
            }

            if manager.state == .downloading || manager.state == .processing || manager.state == .completed {
                ProgressView(value: manager.state == .processing ? nil : manager.progress)
                    .progressViewStyle(.linear)
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var statusColor: Color {
        switch manager.state {
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .orange
        default: return .primary
        }
    }

    // MARK: - Logs
    private var logSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Console Output")
                    .font(.headline)
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(manager.logOutput, forType: .string)
                }
                .font(.caption)
                Button("Clear") {
                    manager.logOutput = ""
                }
                .font(.caption)
            }

            ScrollView {
                Text(manager.logOutput.isEmpty ? "No output yet." : manager.logOutput)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(8)
            }
            .frame(height: 140)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Recent Downloads
    private var recentDownloadsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent Downloads")
                .font(.headline)

            ForEach(manager.recentDownloads) { item in
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text("\(item.format) • \(item.filePath)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer()

                    Button {
                        let url = URL(fileURLWithPath: item.filePath)
                        loadMedia(url: url, title: item.title, autoPlay: true)
                    } label: {
                        Label("Watch", systemImage: "play.fill")
                    }
                    .font(.caption)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                    Button("Reveal in Finder") {
                        let url = URL(fileURLWithPath: item.filePath)
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .font(.caption)
                }
                .padding(8)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Video Player
    private var videoPlayerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Watch Videos", systemImage: "play.tv")
                    .font(.headline)

                Spacer()

                Button {
                    chooseMediaFile()
                } label: {
                    Label("Open File...", systemImage: "folder.badge.plus")
                }
                .font(.caption)

                if player != nil {
                    if let playingURL {
                        Button("Reveal") {
                            NSWorkspace.shared.activateFileViewerSelecting([playingURL])
                        }
                        .font(.caption)
                    }

                    Button("Close") {
                        closePlayer()
                    }
                    .font(.caption)
                }
            }

            if let player {
                if !playingTitle.isEmpty {
                    Text(playingTitle)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                VideoPlayer(player: player)
                    .frame(maxWidth: isPortraitVideo ? 270 : .infinity)
                    .frame(height: isPortraitVideo ? 480 : 320)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("No video loaded")
                        .font(.subheadline.weight(.medium))
                    Text("Download a video above, click Watch on a recent download, or open a local file.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 140)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func loadMedia(url: URL, title: String, autoPlay: Bool) {
        player?.pause()
        isPortraitVideo = false
        let newPlayer = AVPlayer(url: url)
        player = newPlayer
        playingTitle = title
        playingURL = url
        if autoPlay {
            newPlayer.play()
        }

        Task {
            let asset = AVURLAsset(url: url)
            if let track = try? await asset.loadTracks(withMediaType: .video).first {
                let naturalSize = (try? await track.load(.naturalSize)) ?? .zero
                let transform = (try? await track.load(.preferredTransform)) ?? .identity
                let transformed = naturalSize.applying(transform)
                let width = abs(transformed.width)
                let height = abs(transformed.height)
                await MainActor.run {
                    if playingURL == url, width > 0, height > 0 {
                        isPortraitVideo = height > width
                    }
                }
            }
        }
    }

    private func closePlayer() {
        player?.pause()
        player = nil
        playingTitle = ""
        playingURL = nil
        isPortraitVideo = false
    }

    private func chooseMediaFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = outputDirectory
        panel.allowedContentTypes = [.movie, .video, .audio, .mpeg4Movie, .mp3]
        if panel.runModal() == .OK, let url = panel.url {
            let title = url.deletingPathExtension().lastPathComponent
            loadMedia(url: url, title: title, autoPlay: true)
        }
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = outputDirectory
        if panel.runModal() == .OK, let url = panel.url {
            outputDirectory = url
        }
    }
}
