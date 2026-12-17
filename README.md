# Media Saver

Author: Nguyen Ngo Luan

Flutter app for macOS, Ubuntu/Linux, Windows, iOS, and Android. It saves direct video and photo URLs, scans basic HTML pages, and uses the official `yt-dlp` extractor for dynamic video sites on macOS.

## Project modules

- `lib/app`: app setup and theme
- `lib/features/home`: paste-link, results, folder selection, and save UI
- `lib/features/media`: media model, HTML scanner, and yt-dlp integration
- `lib/features/download`: direct file download and collision-safe naming
- `lib/features/storage`: platform folder selection and default location

## Run

Install Flutter for your platform, then run `flutter pub get` followed by `flutter run`.

## Link support

- Direct HTTP(S) video and image URLs work on all supported platforms.
- Simple HTML pages are scanned for embedded video, source, image, and Open Graph image URLs.
- On macOS, YouTube videos and playlists plus other sites supported by yt-dlp are extracted as selectable media items with thumbnails. Available video formats show their resolution and estimated size before saving. High quality video/audio pairs use FFmpeg when it is available; without FFmpeg, only formats with video and audio already combined are offered.
- App icons follow the ink-wash artwork across macOS, iOS, Android, Windows, and Linux.
- The first scan of a dynamic source downloads the official yt-dlp and Deno binaries into the app's Application Support folder and checks their published SHA-256 checksums.
- Successful downloads are recorded locally with the saved file path, original URL, and save time. On desktop, the history view can open the containing folder.
- On macOS, the optional “Use Facebook browser session” setting lets yt-dlp read cookies from Safari, Chrome, Firefox, Edge, or Brave for Facebook links. It is off by default; the app stores only the selected browser name and does not save cookie values.
- Extractor errors can be copied from the red error panel. Facebook links redirected to `login.php` are reported as login/private-content access issues.
- YouTube Shorts use the YouTube extractor. Instagram Reels/Stories and Facebook Reels may work when the extractor can access them. Login-gated, private, DRM-protected, and changing site flows may fail; Facebook Stories are not currently promised.
- The macOS target is not App Sandbox signed because the app launches yt-dlp and Deno subprocesses. This configuration is intended for local Xcode builds, not Mac App Store distribution.

Site support can change as providers change their pages. Only download media you have permission to save.

## Package a macOS installer

Run `scripts/package_macos_dmg.sh` after installing Flutter and Xcode. The script builds the release app and creates `outputs/Media-Saver-macOS.dmg`. The app is ad-hoc signed for local use and is not notarized for public distribution.
