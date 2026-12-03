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
            VStack(alignment: .leading, spacing: 14) {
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
        .frame(minWidth: 660, minHeight: 580)
        .background(VisualEffectBackground())
        .navigationTitle("YouTube Downloader")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(manager.dependenciesReady ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(manager.dependenciesReady ? "yt-dlp Ready" : "yt-dlp Missing")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.quaternary.opacity(0.5), in: Capsule())
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    chooseMediaFile()
                } label: {
                    Label("Open Video", systemImage: "film")
                }
                .help("Open a local video or audio file to watch")
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showLogs.toggle()
                    }
                } label: {
                    Label("Console", systemImage: showLogs ? "terminal.fill" : "terminal")
                }
                .help(showLogs ? "Hide Console Output" : "Show Console Output")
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
        .background(Color.orange.opacity(0.10))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - URL Input
    private var urlSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Video URL", systemImage: "link")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                        .font(.subheadline)

                    TextField("Paste a YouTube or Shorts link...", text: $urlString)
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
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button {
                    if let pasted = NSPasteboard.general.string(forType: .string) {
                        urlString = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .disabled(manager.state.isActive)

                Button("Fetch Info") {
                    Task { await manager.fetchVideoInfo(urlString: urlString) }
                }
                .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.state.isActive)
            }
        }
        .appleCard()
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
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                @unknown default:
                    thumbnailPlaceholder
                }
            }
            .frame(width: 144, height: 81)
            .background(Color.black.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.4), lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(info.title)
                    .font(.headline)
                    .lineLimit(2)

                HStack(spacing: 12) {
                    Label(info.uploader, systemImage: "person.crop.circle")
                    Label(info.durationString, systemImage: "clock")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .appleCard()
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
        VStack(alignment: .leading, spacing: 12) {
            Label("Format & Destination", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Format")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 80, alignment: .leading)

                    Picker("", selection: $selectedFormat) {
                        ForEach(DownloadFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .disabled(manager.state.isActive)
                }

                GridRow {
                    Text("Quality")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Picker("", selection: $selectedQuality) {
                        ForEach(VideoQuality.allCases) { quality in
                            Text(quality.rawValue).tag(quality)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 200)
                    .disabled(selectedFormat.isAudioOnly || manager.state.isActive)
                }

                GridRow {
                    Text("Save To")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                            Text(outputDirectory.path)
                                .font(.callout)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color(nsColor: .textBackgroundColor).opacity(0.8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                        Button("Choose...") {
                            chooseOutputDirectory()
                        }
                        .disabled(manager.state.isActive)

                        Button {
                            NSWorkspace.shared.open(outputDirectory)
                        } label: {
                            Image(systemName: "arrow.up.forward.square")
                        }
                        .help("Open output folder in Finder")
                    }
                }
            }

            Divider()
                .opacity(0.6)

            HStack(spacing: 22) {
                Toggle("Embed English Subtitles", isOn: $embedSubtitles)
                    .disabled(selectedFormat.isAudioOnly || manager.state.isActive)
                Toggle("Download Full Playlist", isOn: $allowPlaylist)
                    .disabled(manager.state.isActive)
            }
            .font(.subheadline)
        }
        .appleCard()
    }

    // MARK: - Progress & Action
    private var progressAndActionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                statusIcon

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.state.label)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(statusColor)

                    if manager.state == .downloading {
                        HStack(spacing: 12) {
                            Text("\(Int(manager.progress * 100))%")
                                .monospacedDigit()
                            if !manager.speedText.isEmpty {
                                Text(manager.speedText)
                                    .monospacedDigit()
                            }
                            if !manager.etaText.isEmpty {
                                Text("ETA \(manager.etaText)")
                                    .monospacedDigit()
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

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
                    .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !manager.dependenciesReady)
                }
            }

            if manager.state == .downloading || manager.state == .processing || manager.state == .completed {
                ProgressView(value: manager.state == .processing ? nil : manager.progress)
                    .progressViewStyle(.linear)
            }
        }
        .appleCard()
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch manager.state {
        case .idle:
            Image(systemName: "arrow.down.doc")
                .foregroundStyle(.secondary)
        case .fetchingInfo, .downloading, .processing:
            ProgressView()
                .controlSize(.small)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
        case .cancelled:
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.orange)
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

    // MARK: - Logs
    private var logSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Console Output", systemImage: "terminal")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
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
                    .padding(10)
            }
            .frame(height: 140)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.85))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .appleCard()
    }

    // MARK: - Recent Downloads
    private var recentDownloadsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Recent Downloads", systemImage: "clock.arrow.circlepath")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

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

                    Button("Finder") {
                        let url = URL(fileURLWithPath: item.filePath)
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .font(.caption)
                }
                .padding(9)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.7))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.4), lineWidth: 0.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .appleCard()
    }

    // MARK: - Video Player
    private var videoPlayerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Watch Videos", systemImage: "play.tv")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    chooseMediaFile()
                } label: {
                    Label("Open File...", systemImage: "folder.badge.plus")
                }
                .font(.caption)

                if player != nil {
                    if let playingURL {
                        Button("Finder") {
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
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
                    )
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("No Video Loaded")
                        .font(.subheadline.weight(.medium))
                    Text("Download a video above, click Watch on a recent download, or open a local file.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 140)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.6))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 0.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .appleCard()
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

private struct AppleCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
            )
    }
}

private extension View {
    func appleCard() -> some View {
        modifier(AppleCardModifier())
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .windowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
