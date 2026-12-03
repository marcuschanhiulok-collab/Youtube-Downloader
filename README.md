# YouTube Downloader

A native macOS SwiftUI app for downloading YouTube videos and audio using `yt-dlp` and `ffmpeg`.

## Features (v2.0.0)
- Native macOS SwiftUI interface with unified toolbar, translucent materials, and keyboard shortcuts (`⌘↩` download, `⌘O` open video)
- **Download Queue & Multi-URL Support**: Queue multiple URLs (one per line or added while downloading) with per-item progress
- **Persistent Download History**: Saved across restarts with **Watch** and **Finder** actions
- Video preview (title, channel, duration, thumbnail) before downloading
- Format selection: MP4 (Video), Best (Video), MP3 (Audio), M4A (Audio)
- Quality selection: Best Available, 2160p (4K), 1440p, 1080p, 720p, 480p
- Optional English subtitle embedding, thumbnail/metadata embedding, SponsorBlock sponsor skipping, and playlist support
- Built-in **Watch Videos** player (`AVKit`) with playback speed (`0.5×`–`2×`), drag-and-drop support, and automatic portrait `270×480` sizing for YouTube Shorts
- Pre-built `YouTubeDownloader.app` included in the repository

## Requirements
- macOS 13.0+ (Apple Silicon)
- `yt-dlp` and `ffmpeg` installed (e.g. via Homebrew):
  ```bash
  brew install yt-dlp ffmpeg
  ```

## Usage
Double-click `YouTubeDownloader.app` in the repository root, or run:
```bash
open YouTubeDownloader.app
```

## Rebuilding from Source
```bash
./build.sh
```

Thank You for reading.
