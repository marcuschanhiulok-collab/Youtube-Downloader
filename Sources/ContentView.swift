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
        Form {
            if !manager.dependenciesReady {
                missingDependencySection
            }

            urlSection
            optionsSection
            downloadStatusSection
            videoPlayerSection

            if !manager.recentDownloads.isEmpty {
                recentDownloadsSection
            }

            if showLogs {
                logSection
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 660, minHeight: 620)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(manager.dependenciesReady ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(manager.dependenciesReady ? "yt-dlp Ready" : "yt-dlp Missing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary.opacity(0.5), in: Capsule())
                .help(manager.dependenciesReady ? "yt-dlp is installed and ready" : "Install yt-dlp via Homebrew")

                Button {
                    chooseMediaFile()
                } label: {
                    Label("Open Video", systemImage: "film")
                }
                .help("Open a local video or audio file in the player")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showLogs.toggle()
                    }
                } label: {
                    Label(showLogs ? "Hide Console" : "Show Console", systemImage: "terminal")
                }
                .help("Toggle yt-dlp console output")
            }
        }
        .onChange(of: manager.recentDownloads) { newDownloads in
            if let latest = newDownloads.first {
                let url = URL(fileURLWithPath: latest.filePath)
                if FileManager.default.fileExists(atPath: url.path) {
                    loadMedia(url: url, title: latest.title, autoPlay: false)
                }
            }
        }
    }

    // MARK: - Missing Dependency
    private var missingDependencySection: some View {
        Section {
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
            .padding(.vertical, 4)
        }
    }

    // MARK: - URL & Preview
    private var urlSection: some View {
        Section("Video Link") {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .foregroundStyle(.secondary)

                TextField("https://www.youtube.com/watch?v=...", text: $urlString)
                    .textFieldStyle(.plain)
                    .disabled(manager.state.isActive)
                    .onSubmit {
                        Task { await manager.fetchVideoInfo(urlString: urlString) }
                    }

                if !urlString.isEmpty {
                    Button {
                        urlString = ""
                        manager.videoInfo = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.state.isActive)
                }

                Divider()
                    .frame(height: 16)

                Button("Paste") {
                    if let pasted = NSPasteboard.general.string(forType: .string) {
                        urlString = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                .disabled(manager.state.isActive)

                Button("Fetch Info") {
                    Task { await manager.fetchVideoInfo(urlString: urlString) }
                }
                .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.state.isActive)
            }
            .padding(.vertical, 2)

            if let info = manager.videoInfo {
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
                                .controlSize(.small)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        @unknown default:
                            thumbnailPlaceholder
                        }
                    }
                    .frame(width: 128, height: 72)
                    .background(Color.black.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )

                    VStack(alignment: .leading, spacing: 5) {
                        Text(info.title)
                            .font(.headline)
                            .lineLimit(2)
                        HStack(spacing: 12) {
                            Label(info.uploader, systemImage: "person.crop.circle")
                            Label(info.durationString, systemImage: "clock")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var thumbnailPlaceholder: some View {
        ZStack {
            Color.secondary.opacity(0.12)
            Image(systemName: "play.rectangle.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Options
    private var optionsSection: some View {
        Section("Options") {
            LabeledContent("Format") {
                Picker("Format", selection: $selectedFormat) {
                    ForEach(DownloadFormat.allCases) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .disabled(manager.state.isActive)
            }

            LabeledContent("Quality") {
                Picker("Quality", selection: $selectedQuality) {
                    ForEach(VideoQuality.allCases) { quality in
                        Text(quality.rawValue).tag(quality)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 200)
                .disabled(selectedFormat.isAudioOnly || manager.state.isActive)
            }

            LabeledContent("Save To") {
                HStack(spacing: 8) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: outputDirectory.path))
                        .resizable()
                        .frame(width: 16, height: 16)

                    Text(outputDirectory.lastPathComponent)
                        .font(.body)
                        .lineLimit(1)
                        .help(outputDirectory.path)

                    Button("Choose...") {
                        chooseOutputDirectory()
                    }
                    .disabled(manager.state.isActive)

                    Button {
                        NSWorkspace.shared.open(outputDirectory)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                    }
                    .buttonStyle(.borderless)
                    .help("Open folder in Finder")
                }
            }

            Toggle("Embed English Subtitles", isOn: $embedSubtitles)
                .disabled(selectedFormat.isAudioOnly || manager.state.isActive)

            Toggle("Download Full Playlist", isOn: $allowPlaylist)
                .disabled(manager.state.isActive)
        }
    }

    // MARK: - Download Status & Action
    private var downloadStatusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(manager.state.label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(statusColor)

                        if manager.state == .downloading {
                            HStack(spacing: 12) {
                                Text("\(Int(manager.progress * 100))%")
                                if !manager.speedText.isEmpty {
                                    Text(manager.speedText)
                                }
                                if !manager.etaText.isEmpty {
                                    Text("ETA \(manager.etaText)")
                                }
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if manager.state.isActive {
                        Button("Cancel", role: .cancel) {
                            manager.cancelCurrentTask()
                        }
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
                        .keyboardShortcut(.defaultAction)
                        .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !manager.dependenciesReady)
                    }
                }

                if manager.state == .downloading || manager.state == .processing || manager.state == .completed {
                    ProgressView(value: manager.state == .processing ? nil : manager.progress)
                        .progressViewStyle(.linear)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var statusColor: Color {
        switch manager.state {
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .orange
        default: return .primary
        }
    }

    // MARK: - Video Player
    private var videoPlayerSection: some View {
        Section {
            if let player {
                VStack(spacing: 10) {
                    HStack {
                        Label(playingTitle.isEmpty ? "Now Playing" : playingTitle, systemImage: "play.tv")
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer()

                        if let playingURL {
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([playingURL])
                            } label: {
                                Image(systemName: "folder")
                            }
                            .buttonStyle(.borderless)
                            .help("Reveal in Finder")
                        }

                        Button {
                            closePlayer()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Close Player")
                    }

                    VideoPlayer(player: player)
                        .frame(maxWidth: isPortraitVideo ? 270 : .infinity)
                        .frame(height: isPortraitVideo ? 480 : 320)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                        )
                        .frame(maxWidth: .infinity)
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "play.tv")
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    Text("No Video Loaded")
                        .font(.subheadline.weight(.medium))
                    Text("Download a video, click Watch below, or open a local file.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open File...") {
                        chooseMediaFile()
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
        } header: {
            Text("Watch")
        }
    }

    // MARK: - Recent Downloads
    private var recentDownloadsSection: some View {
        Section("Recent Downloads") {
            ForEach(manager.recentDownloads) { item in
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.filePath))
                        .resizable()
                        .frame(width: 24, height: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text(item.format)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        let url = URL(fileURLWithPath: item.filePath)
                        loadMedia(url: url, title: item.title, autoPlay: true)
                    } label: {
                        Label("Watch", systemImage: "play.fill")
                    }
                    .controlSize(.small)

                    Button {
                        let url = URL(fileURLWithPath: item.filePath)
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Image(systemName: "magnifyingglass.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Reveal in Finder")
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Console Output
    private var logSection: some View {
        Section {
            ScrollView {
                Text(manager.logOutput.isEmpty ? "No output yet." : manager.logOutput)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 130)
        } header: {
            HStack {
                Text("Console")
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
        }
    }

    // MARK: - Helpers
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
