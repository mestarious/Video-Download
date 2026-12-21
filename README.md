# Video Downloader 360

A video downloader app built with Flutter. The same code runs on **Android** and **iOS**.

## Features
- **Built-in browser** with 20 sites: Instagram, Facebook, TikTok, X, Reddit, Pinterest, Vimeo, Dailymotion, Tumblr, LinkedIn, Twitch, Imgur, Bilibili, Rumble, TED, 9GAG, VK, Streamable, Snapchat and Likee. You can also paste any link or search the web.
- **Paste to download:** copy a video link, then tap **Paste** (or paste into the box). Video Downloader 360 opens it, finds the video and starts the download by itself.
- **No YouTube:** YouTube links (youtube.com, youtu.be) are not downloaded, to follow Google Play policy. Pasting one, or opening YouTube in the browser, shows "YouTube links aren't supported."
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
flutter build apk --release --split-per-abi   # Android → build/app/outputs/flutter-apk/app-arm64-v8a-release.apk (fits almost all phones)
flutter build ipa                    # iOS (needs a Mac with Xcode + Apple developer account)
```

## Known limits
- Videos streamed in pieces (HLS `.m3u8` / DASH) or protected with DRM can't be saved.
- Downloads run while the app is open. If you close the app, a download stops and you can retry it from the Downloads tab.
- The ad blocker only stops redirects to known ad sites. It does not remove ads shown inside a page.
- The release APK is signed with the debug key. Add your own signing key before you publish it.

## Screenshots
![Onboarding and home](docs/screens_1.png)
![Paste a link, downloads and library](docs/screens_2.png)
![Settings and help](docs/screens_3.png)
