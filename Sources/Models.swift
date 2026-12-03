import Foundation

enum DownloadFormat: String, CaseIterable, Identifiable, Codable {
    case mp4 = "MP4 (Video)"
    case bestVideo = "Best (Video)"
    case mp3 = "MP3 (Audio)"
    case m4a = "M4A (Audio)"

    var id: String { rawValue }

    var isAudioOnly: Bool {
        switch self {
        case .mp3, .m4a:
            return true
        case .mp4, .bestVideo:
            return false
        }
    }
}

enum VideoQuality: String, CaseIterable, Identifiable, Codable {
    case best = "Best Available"
    case p2160 = "2160p (4K)"
    case p1440 = "1440p (2K)"
    case p1080 = "1080p (HD)"
    case p720 = "720p (HD)"
    case p480 = "480p (SD)"

    var id: String { rawValue }

    var maxHeight: Int? {
        switch self {
        case .best: return nil
        case .p2160: return 2160
        case .p1440: return 1440
        case .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        }
    }
}

struct VideoInfo: Equatable {
    let title: String
    let uploader: String
    let durationString: String
    let thumbnailURL: URL?
}

enum DownloadState: Equatable {
    case idle
    case fetchingInfo
    case downloading
    case processing
    case completed
    case failed(String)
    case cancelled

    var isActive: Bool {
        switch self {
        case .fetchingInfo, .downloading, .processing:
            return true
        default:
            return false
        }
    }

    var label: String {
        switch self {
        case .idle: return "Ready"
        case .fetchingInfo: return "Fetching video info..."
        case .downloading: return "Downloading..."
        case .processing: return "Merging / Converting..."
        case .completed: return "Completed"
        case .failed(let message): return "Failed: \(message)"
        case .cancelled: return "Cancelled"
        }
    }
}

enum QueueItemStatus: Equatable {
    case queued
    case downloading
    case processing
    case completed
    case failed(String)
    case cancelled

    var isActive: Bool {
        switch self {
        case .downloading, .processing:
            return true
        default:
            return false
        }
    }

    var label: String {
        switch self {
        case .queued: return "Queued"
        case .downloading: return "Downloading"
        case .processing: return "Processing"
        case .completed: return "Completed"
        case .failed(let msg): return "Failed: \(msg)"
        case .cancelled: return "Cancelled"
        }
    }
}

struct QueueItem: Identifiable, Equatable {
    let id = UUID()
    let urlString: String
    var title: String
    let format: DownloadFormat
    let quality: VideoQuality
    let outputDirectory: URL
    let embedSubtitles: Bool
    let allowPlaylist: Bool
    let embedMetadata: Bool
    let skipSponsors: Bool
    var status: QueueItemStatus = .queued
    var progress: Double = 0.0
    var speedText: String = ""
    var etaText: String = ""
    var filePath: String?
}

struct DownloadRecord: Identifiable, Equatable, Codable {
    let id: UUID
    let title: String
    let format: String
    let filePath: String
    let date: Date

    init(id: UUID = UUID(), title: String, format: String, filePath: String, date: Date) {
        self.id = id
        self.title = title
        self.format = format
        self.filePath = filePath
        self.date = date
    }
}
