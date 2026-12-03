# Changelog

## v2.0.0
- **Download Queue & Multi-URL Support**: Paste multiple URLs (one per line) or queue additional downloads while another is in progress, with per-item progress bars and cancel/remove controls.
- **Persistent Download History**: History is saved across app launches in `~/Library/Application Support/YouTubeDownloader/history.json`, with one-click **Watch**, **Finder**, and item removal.
- **Player Enhancements**:
  - Playback speed selector (`0.5×`, `1×`, `1.25×`, `1.5×`, `2×`).
  - Automatic compact height (`110pt`) for audio-only files (`.mp3`/`.m4a`), `270×480` portrait frame for YouTube Shorts, and `320pt` landscape frame for regular videos.
  - Drag & drop local video/audio files onto the player or URLs onto the URL bar.
- **SponsorBlock & Metadata Embedding**:
  - Toggle to embed thumbnails & metadata (`--add-metadata --embed-thumbnail`).
  - Toggle to skip sponsor segments via SponsorBlock (`--sponsorblock-remove sponsor,selfpromo`).
- **Native macOS Design**: Unified toolbar (`⌘O` to open video, `⌘↩` to download/queue), translucent `.regularMaterial` cards, segmented format picker, and `NSVisualEffectView` window background.

## v1.0.0
- Initial release with native SwiftUI macOS `.app` bundle, `yt-dlp` & `ffmpeg` integration, video preview, and built-in `AVKit` player.
