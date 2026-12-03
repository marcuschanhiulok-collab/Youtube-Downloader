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
    @State private var embedMetadata: Bool = true
    @State private var skipSponsors: Bool = false
    @State private var showLogs: Bool = false

    @State private var player: AVPlayer?
    @State private var playingTitle: String = ""
    @State private var playingURL: URL?
    @State private var isPortraitVideo: Bool = false
    @State private var isAudioOnlyMedia: Bool = false
    @State private var playbackRate: Float = 1.0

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

                if !manager.queue.isEmpty {
                    queueSection
                }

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
        .frame(minWidth: 680, minHeight: 600)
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
                .keyboardShortcut("o", modifiers: .command)
                .help("Open a local video or audio file (⌘O)")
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
            HStack {
                Label("Video URL", systemImage: "link")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Supports single links or multiple URLs (one per line)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                        .font(.subheadline)

                    TextField("Paste a YouTube or Shorts link...", text: $urlString, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.plain)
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

                Button("Fetch Info") {
                    Task { await manager.fetchVideoInfo(urlString: urlString) }
                }
                .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.state == .fetchingInfo)
            }
        }
        .appleCard()
        .onDrop(of: [.url, .plainText], isTargeted: nil) { providers in
            handleURLDrop(providers)
        }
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
                    .disabled(selectedFormat.isAudioOnly)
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

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                Toggle("Embed English Subtitles", isOn: $embedSubtitles)
                    .disabled(selectedFormat.isAudioOnly)
                Toggle("Download Full Playlist", isOn: $allowPlaylist)
                Toggle("Embed Thumbnail & Metadata", isOn: $embedMetadata)
                Toggle("Skip Sponsors (SponsorBlock)", isOn: $skipSponsors)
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

                if manager.isQueueActive || manager.state == .fetchingInfo {
                    Button("Cancel Current", role: .destructive) {
                        manager.cancelCurrentTask()
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    manager.enqueueDownload(
                        urlString: urlString,
                        format: selectedFormat,
                        quality: selectedQuality,
                        outputDirectory: outputDirectory,
                        embedSubtitles: embedSubtitles,
                        allowPlaylist: allowPlaylist,
                        embedMetadata: embedMetadata,
                        skipSponsors: skipSponsors
                    )
                    urlString = ""
                    manager.videoInfo = nil
                } label: {
                    Label(manager.isQueueActive ? "Add to Queue" : "Download", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !manager.dependenciesReady)
            }

            if manager.state == .downloading || manager.state == .processing || manager.state == .completed {
                ProgressView(value: manager.state == .processing ? nil : manager.progress)
                    .progressViewStyle(.linear)
            }
        }
        .appleCard()
    }

    // MARK: - Download Queue
    private var queueSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Download Queue (\(manager.queue.count))", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear Finished") {
                    manager.clearFinishedQueue()
                }
                .font(.caption)
            }

            ForEach(manager.queue) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        queueStatusIcon(for: item.status)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            HStack(spacing: 8) {
                                Text(item.format.rawValue)
                                Text("•")
                                Text(item.status.label)
                                if item.status == .downloading {
                                    Text("\(Int(item.progress * 100))%")
                                        .monospacedDigit()
                                    if !item.speedText.isEmpty {
                                        Text(item.speedText)
                                            .monospacedDigit()
                                    }
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            manager.removeQueueItem(id: item.id)
                        } label: {
                            Image(systemName: item.status.isActive ? "stop.circle" : "xmark.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(item.status.isActive ? "Cancel" : "Remove")
                    }

                    if item.status == .downloading || item.status == .processing {
                        ProgressView(value: item.status == .processing ? nil : item.progress)
                            .progressViewStyle(.linear)
                    }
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

    @ViewBuilder
    private func queueStatusIcon(for status: QueueItemStatus) -> some View {
        switch status {
        case .queued:
            Image(systemName: "clock")
                .foregroundStyle(.secondary)
        case .downloading, .processing:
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

    // MARK: - Recent Downloads (Persistent)
    private var recentDownloadsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Download History", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear History") {
                    manager.clearHistory()
                }
                .font(.caption)
            }

            ForEach(manager.recentDownloads) { item in
                let fileExists = FileManager.default.fileExists(atPath: item.filePath)
                HStack(spacing: 10) {
                    Image(systemName: fileExists ? "checkmark.circle.fill" : "questionmark.circle")
                        .foregroundStyle(fileExists ? .green : .secondary)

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

                    if fileExists {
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

                    Button {
                        manager.removeHistoryItem(id: item.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Remove from history")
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

                if player != nil {
                    Picker("Speed", selection: $playbackRate) {
                        Text("0.5×").tag(Float(0.5))
                        Text("1×").tag(Float(1.0))
                        Text("1.25×").tag(Float(1.25))
                        Text("1.5×").tag(Float(1.5))
                        Text("2×").tag(Float(2.0))
                    }
                    .labelsHidden()
                    .frame(width: 78)
                    .onChange(of: playbackRate) { newRate in
                        if let player, player.rate != 0 {
                            player.rate = newRate
                        }
                    }
                }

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
                    HStack(spacing: 6) {
                        Image(systemName: isAudioOnlyMedia ? "music.note" : "film")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        Text(playingTitle)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                VideoPlayer(player: player)
                    .frame(maxWidth: isPortraitVideo ? 270 : .infinity)
                    .frame(height: isAudioOnlyMedia ? 110 : (isPortraitVideo ? 480 : 320))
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
                    Text("Download a video above, click Watch in history, or drag & drop a media file here.")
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
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleFileDrop(providers)
        }
    }

    // MARK: - Helpers
    private func loadMedia(url: URL, title: String, autoPlay: Bool) {
        player?.pause()
        isPortraitVideo = false
        isAudioOnlyMedia = false
        let newPlayer = AVPlayer(url: url)
        player = newPlayer
        playingTitle = title
        playingURL = url
        if autoPlay {
            newPlayer.play()
            newPlayer.rate = playbackRate
        }

        Task {
            let asset = AVURLAsset(url: url)
            let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
            if let track = videoTracks.first {
                let naturalSize = (try? await track.load(.naturalSize)) ?? .zero
                let transform = (try? await track.load(.preferredTransform)) ?? .identity
                let transformed = naturalSize.applying(transform)
                let width = abs(transformed.width)
                let height = abs(transformed.height)
                await MainActor.run {
                    if playingURL == url, width > 0, height > 0 {
                        isPortraitVideo = height > width
                        isAudioOnlyMedia = false
                    }
                }
            } else {
                await MainActor.run {
                    if playingURL == url {
                        isAudioOnlyMedia = true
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
        isAudioOnlyMedia = false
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

    private func handleURLDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            urlString = urlString.isEmpty ? url.absoluteString : "\(urlString)\n\(url.absoluteString)"
                        }
                    } else if let url = item as? URL {
                        Task { @MainActor in
                            urlString = urlString.isEmpty ? url.absoluteString : "\(urlString)\n\(url.absoluteString)"
                        }
                    }
                }
                return true
            }
        }
        return false
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            let title = url.deletingPathExtension().lastPathComponent
                            loadMedia(url: url, title: title, autoPlay: true)
                        }
                    }
                }
                return true
            }
        }
        return false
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
