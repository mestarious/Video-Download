# Video Downloader 360

A video downloader app built with Flutter. The same code runs on **Android** and **iOS**.

## Features
- **Built-in browser** with 20 sites: Instagram, Facebook, TikTok, X, Reddit, Pinterest, Vimeo, Dailymotion, Tumblr, LinkedIn, Twitch, Imgur, Bilibili, Rumble, TED, 9GAG, VK, Streamable, Snapchat and Likee. You can also paste any link or search the web.
- **Paste to download:** copy a video link, then tap **Paste** (or paste into the box). Video Downloader 360 opens it, finds the video and starts the download by itself.
- **Quality choice (paste only):** for YouTube video, Short and youtu.be links, pasting shows every quality available: 4K, 2K, 1080p, 720p, 480p, 360p… plus *Audio only (M4A)*. HD picture and sound are joined on the phone with ffmpeg (no re-encoding, so it's fast and lossless). YouTube is deliberately not shown anywhere in the app (no tile, no browsing download button) to keep clear of store policies.
- Videos found while browsing show their quality when the link names it (e.g. 720p).
- **Video detection while browsing:** play a video and the Download button turns red. Tap it, then tap **Get**.
- **Downloads tab:** live progress, cancel, retry, remove, plus a progress notification on Android and a "done" notification on iOS.
- **Library tab:** a built-in player (play/pause, ±10 s, seek bar, rotate). You can share or delete each video.
- **Settings:** Wi-Fi only, save to gallery, ad and pop-up blocking, choice of search engine (Google, Bing or DuckDuckGo), and buttons to clear the cache, history and cookies.
- **Help pages:** onboarding, a disclaimer, a "How to download" guide, and the privacy and terms pages.
- Desktop-site mode, history, bookmarks and light/dark theme.

## Build
```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi   # Android → build/app/outputs/flutter-apk/app-arm64-v8a-release.apk (~37 MB, fits almost all phones)
flutter build ipa                    # iOS (needs a Mac with Xcode + Apple developer account)
```

## Known limits
- Videos streamed in pieces (HLS `.m3u8` / DASH) or protected with DRM can't be saved.
- Pasted YouTube links: 2K/4K are only offered on Android and saved as WebM (VP9), because YouTube offers those sizes only in formats iPhones can't play; up to 1080p is saved as MP4 (H.264) and plays everywhere. Private, age-restricted and members-only videos can't be downloaded. YouTube changes often, so update the `youtube_explode_dart` package when downloads stop working. Google Play does not allow YouTube downloaders, so share the APK directly.
- Downloads run while the app is open. If you close the app, a download stops and you can retry it from the Downloads tab.
- The ad blocker only stops redirects to known ad sites. It does not remove ads shown inside a page.
- The release APK is signed with the debug key. Add your own signing key before you publish it.

## Screenshots
![Onboarding and home](docs/screens_1.png)
![Paste a link, downloads and library](docs/screens_2.png)
![Settings and help](docs/screens_3.png)
![Quality choice](docs/quality_1.png)
![Quality list, downloads, library](docs/quality_2.png)
