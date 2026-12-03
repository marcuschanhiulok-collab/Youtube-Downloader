# YouTube Downloader

A native macOS SwiftUI app for downloading YouTube videos and audio using `yt-dlp` and `ffmpeg`.

## Features
- Native macOS SwiftUI interface
- Video preview (title, channel, duration, thumbnail) before downloading
- Format selection: MP4 (Video), Best (Video), MP3 (Audio), M4A (Audio)
- Quality selection: Best Available, 2160p (4K), 1440p, 1080p, 720p, 480p
- Optional English subtitle embedding and playlist support
- Real-time download progress, speed, and ETA
- Recent downloads list with one-click **Watch** and **Reveal in Finder**
- Built-in **Watch Videos** player (`AVKit`) for playing downloaded or local video/audio files directly inside the app
- Expandable console output for debugging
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
