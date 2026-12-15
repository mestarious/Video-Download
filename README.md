# VidGrab

A video downloader app built with Flutter. The same code runs on **Android** and **iOS**.

## Features
- **Built-in browser** with 20 sites: Instagram, Facebook, TikTok, X, Reddit, Pinterest, Vimeo, Dailymotion, Tumblr, LinkedIn, Twitch, Imgur, Bilibili, Rumble, TED, 9GAG, VK, Streamable, Snapchat and Likee. You can also paste any link or search the web.
- **Video detection:** play a video and the Download button turns red. Tap it, then tap **Get**. Pasting a direct `.mp4` link downloads it right away.
- **Downloads tab:** live progress, cancel, retry, remove, plus a progress notification on Android and a "done" notification on iOS.
- **Library tab:** a built-in player (play/pause, ±10 s, seek bar, rotate). You can share or delete each video.
- **Settings:** Wi-Fi only, save to gallery, ad and pop-up blocking, choice of search engine (Google, Bing or DuckDuckGo), and buttons to clear the cache, history and cookies.
- **Help pages:** onboarding, a disclaimer, a "How to download" guide, and the privacy and terms pages.
- Desktop-site mode, history, bookmarks and light/dark theme.

## Build
```bash
flutter pub get
flutter test
flutter build apk --release          # Android → build/app/outputs/flutter-apk/app-release.apk
flutter build ipa                    # iOS (needs a Mac with Xcode + Apple developer account)
```

## Known limits
- Videos streamed in pieces (HLS `.m3u8` / DASH) or protected with DRM can't be saved. YouTube is not included.
- Downloads run while the app is open. If you close the app, a download stops and you can retry it from the Downloads tab.
- The ad blocker only stops redirects to known ad sites. It does not remove ads shown inside a page.
- The release APK is signed with the debug key. Add your own signing key before you publish it.
