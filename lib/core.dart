import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

const appVersion = '1.0.0';

// ---------------------------------------------------------------- URL helpers

const _videoExt = ['mp4', 'webm', 'mov', 'm4v', '3gp', 'mkv'];

/// True when [url] points at a whole, directly downloadable video file.
/// Streaming playlists (m3u8/mpd) and blob: URLs are not downloadable as one file.
bool isVideoUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null || (u.scheme != 'http' && u.scheme != 'https')) return false;
  final path = u.path.toLowerCase();
  if (path.endsWith('.m3u8') || path.endsWith('.mpd') || path.endsWith('.ts')) return false;
  // YouTube's player loads picture-only/sound-only chunks; YouTube is handled by youTubeInfo instead.
  if (u.host.endsWith('googlevideo.com')) return false;
  if (_videoExt.any((e) => path.endsWith('.$e'))) return true;
  return url.toLowerCase().contains('mime=video') || url.toLowerCase().contains('mime_type=video');
}

/// Facebook/Instagram CDNs request videos in byte-range chunks; dropping the
/// range params returns the full file.
String cleanVideoUrl(String url) => url
    // String edit, not Uri rebuild: re-encoding would break signed CDN URLs.
    .replaceAll(RegExp(r'(?<=[?&])(bytestart|byteend)=[^&#]*&?'), '')
    .replaceFirst(RegExp(r'[?&](?=#|$)'), '');

/// Turns what the user typed into a URL: a web address or a search.
String toUrl(String input, String engine) {
  final t = input.trim();
  if (t.startsWith('http://') || t.startsWith('https://')) return t;
  if (!t.contains(' ') && RegExp(r'^[\w-]+(\.[\w-]+)+(:\d+)?(/.*)?$').hasMatch(t)) return 'https://$t';
  return (searchEngines[engine] ?? searchEngines['Google']!) + Uri.encodeQueryComponent(t);
}

const searchEngines = {
  'Google': 'https://www.google.com/search?q=',
  'Bing': 'https://www.bing.com/search?q=',
  'DuckDuckGo': 'https://duckduckgo.com/?q=',
};

/// The video ID of a YouTube video, Short, live or youtu.be link; null for anything else.
String? youTubeId(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  final host = u.host.replaceFirst(RegExp(r'^(www|m|music)\.'), '');
  String? id;
  if (host == 'youtu.be') {
    id = u.pathSegments.firstOrNull;
  } else if (host == 'youtube.com') {
    id = u.path == '/watch'
        ? u.queryParameters['v']
        : RegExp(r'^/(?:shorts|live|embed)/([\w-]+)').firstMatch(u.path)?.group(1);
  }
  return id != null && RegExp(r'^[\w-]{11}$').hasMatch(id) ? id : null;
}

/// How many characters were inserted going from [before] to [after] (typing gives 1, a paste gives many).
int insertedLength(String before, String after) {
  var p = 0;
  while (p < before.length && p < after.length && before[p] == after[p]) {
    p++;
  }
  var q = 0;
  while (q < before.length - p && q < after.length - p && before[before.length - 1 - q] == after[after.length - 1 - q]) {
    q++;
  }
  return after.length - p - q;
}

/// Friendly name for a video height: 2160 → "4K (2160p)".
String qualityName(int height) => switch (height) {
      >= 2160 => '4K (${height}p)',
      >= 1440 => '2K (${height}p)',
      >= 1080 => 'Full HD (${height}p)',
      >= 720 => 'HD (${height}p)',
      _ => '${height}p',
    };

/// Which file type to save a YouTube quality as, from the picture-only streams offered at that height
/// as (container, codec) pairs: H.264 MP4 plays everywhere; VP9 WebM plays on Android only.
String? youTubeExt(Iterable<(String, String)> streams, {required bool ios}) {
  if (streams.any((s) => s.$1 == 'mp4' && s.$2.startsWith('avc1'))) return 'mp4';
  if (!ios && streams.any((s) => s.$1 == 'webm')) return 'webm';
  return null;
}

/// The quality a video URL names, such as "720p" for ".../clip_720p.mp4" or "...1280x720...", if any.
String? guessQuality(String url) {
  final m = RegExp(r'(?:^|[^\d])(\d{3,4})p(?:[^a-z]|$)').firstMatch(url) ?? RegExp(r'\d{3,4}x(\d{3,4})').firstMatch(url);
  final h = int.tryParse(m?.group(1) ?? '');
  return h != null && h >= 144 && h <= 4320 ? '${h}p' : null;
}

/// A safe file name for a downloaded video.
String fileNameFor(String url, String title, {String? ext}) {
  ext ??= _videoExt.firstWhere((e) => Uri.parse(url).path.toLowerCase().endsWith('.$e'), orElse: () => 'mp4');
  var base = title.replaceAll(RegExp(r'[^\w\- ]+'), '').trim();
  if (base.isEmpty) base = 'video';
  if (base.length > 40) base = base.substring(0, 40).trim();
  return '${base}_${DateTime.now().millisecondsSinceEpoch}.$ext';
}

String fmtBytes(num b) {
  if (b <= 0) return '0 B';
  const u = ['B', 'KB', 'MB', 'GB'];
  var i = 0;
  var v = b.toDouble();
  while (v >= 1024 && i < u.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${u[i]}';
}

// shortcut: main-frame navigations only (webview_flutter cannot filter sub-resources); upgrade to a native content blocker if ads get through.
const adHosts = [
  'doubleclick.net', 'googlesyndication.com', 'googleadservices.com', 'adservice.google.com',
  'popads.net', 'popcash.net', 'propellerads.com', 'adsterra.com', 'exoclick.com', 'trafficjunky.net',
  'onclickads.net', 'adcash.com', 'taboola.com', 'outbrain.com', 'mgid.com', 'juicyads.com',
];

bool isAdUrl(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return adHosts.any((h) => host == h || host.endsWith('.$h'));
}

// ---------------------------------------------------------------- models

/// One YouTube download choice: [yt] is stored on the Download, [ext] is the file type.
typedef YtOption = ({String label, String yt, String ext, int bytes});

enum DlStatus { running, done, failed, canceled }

class Download {
  Download({required this.id, required this.url, required this.title, required this.path, required this.referer,
      this.yt, this.status = DlStatus.running, this.received = 0, this.total = 0, DateTime? created})
      : created = created ?? DateTime.now();
  final int id;
  final String url, title, path, referer;
  /// For YouTube links: 'audio', 'video' (360p with sound) or a picture height such as '1080'.
  final String? yt;
  DlStatus status;
  int received, total;
  final DateTime created;
  CancelToken? token;
  String? error;

  String get fileName => path.split(Platform.pathSeparator).last;
  double? get progress => total > 0 ? received / total : null;

  Map<String, dynamic> toJson() => {
        'id': id, 'url': url, 'title': title, 'path': path, 'referer': referer, 'yt': yt,
        'status': status.name, 'received': received, 'total': total, 'created': created.toIso8601String(),
      };
  /// [dir] is the current download folder: iOS moves the app's folder on every update.
  factory Download.fromJson(Map<String, dynamic> j, Directory dir) => Download(
        id: j['id'], url: j['url'], title: j['title'], path: '${dir.path}/${(j['path'] as String).split('/').last}', referer: j['referer'] ?? '', yt: j['yt'],
        status: DlStatus.values.byName(j['status']), received: j['received'], total: j['total'],
        created: DateTime.parse(j['created']),
      );
}

class Visit {
  Visit(this.title, this.url, [DateTime? time]) : time = time ?? DateTime.now();
  final String title, url;
  final DateTime time;
  Map<String, dynamic> toJson() => {'title': title, 'url': url, 'time': time.toIso8601String()};
  factory Visit.fromJson(Map<String, dynamic> j) => Visit(j['title'], j['url'], DateTime.parse(j['time']));
}

// ---------------------------------------------------------------- app state

class AppState extends ChangeNotifier {
  late SharedPreferences _p;
  late Directory downloadDir;
  final _notes = FlutterLocalNotificationsPlugin();
  final _dio = Dio();
  final _yt = YoutubeExplode();

  bool onboarded = false, askedNotif = false, wifiOnly = false, blockAds = true, saveToGallery = true, desktopSite = false;
  String engine = 'Google';
  List<Visit> history = [], bookmarks = [];
  List<Download> downloads = [];

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    onboarded = _p.getBool('onboarded') ?? false;
    askedNotif = _p.getBool('askedNotif') ?? false;
    wifiOnly = _p.getBool('wifiOnly') ?? false;
    blockAds = _p.getBool('blockAds') ?? true;
    saveToGallery = _p.getBool('saveToGallery') ?? true;
    desktopSite = _p.getBool('desktopSite') ?? false;
    engine = _p.getString('engine') ?? 'Google';
    _p.remove('vpnConfig'); // the VPN was removed; don't keep its private key around
    history = _list('history', Visit.fromJson);
    bookmarks = _list('bookmarks', Visit.fromJson);
    final base = Platform.isAndroid ? await getExternalStorageDirectory() : null;
    downloadDir = Directory('${(base ?? await getApplicationDocumentsDirectory()).path}/VidGrab');
    await downloadDir.create(recursive: true);
    downloads = _list('downloads', (j) => Download.fromJson(j, downloadDir));
    // Downloads cut off by the app closing cannot resume; let the user retry them.
    for (final d in downloads) {
      if (d.status == DlStatus.running) d.status = DlStatus.failed;
    }
    await _notes.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );
  }

  List<T> _list<T>(String key, T Function(Map<String, dynamic>) f) =>
      (jsonDecode(_p.getString(key) ?? '[]') as List).map((e) => f(e as Map<String, dynamic>)).toList();
  void _saveList(String key, List items) => _p.setString(key, jsonEncode(items));

  void set(String key, Object v) {
    switch (key) {
      case 'onboarded': onboarded = v as bool;
      case 'askedNotif': askedNotif = v as bool;
      case 'wifiOnly': wifiOnly = v as bool;
      case 'blockAds': blockAds = v as bool;
      case 'saveToGallery': saveToGallery = v as bool;
      case 'desktopSite': desktopSite = v as bool;
      case 'engine': engine = v as String;
    }
    v is bool ? _p.setBool(key, v) : _p.setString(key, v as String);
    notifyListeners();
  }

  Future<bool> requestNotifications() async {
    set('askedNotif', true);
    if (Platform.isAndroid) {
      return await _notes
              .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await _notes
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  // ---- history & bookmarks
  void addHistory(String title, String url) {
    if (url.isEmpty || url == 'about:blank') return;
    history.removeWhere((v) => v.url == url);
    history.insert(0, Visit(title.isEmpty ? url : title, url));
    if (history.length > 300) history.removeLast();
    _saveList('history', history);
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    _saveList('history', history);
    notifyListeners();
  }

  void removeVisit(List<Visit> list, Visit v) {
    list.remove(v);
    _saveList(identical(list, history) ? 'history' : 'bookmarks', list);
    notifyListeners();
  }

  bool isBookmarked(String url) => bookmarks.any((b) => b.url == url);

  void toggleBookmark(String title, String url) {
    isBookmarked(url) ? bookmarks.removeWhere((b) => b.url == url) : bookmarks.insert(0, Visit(title.isEmpty ? url : title, url));
    _saveList('bookmarks', bookmarks);
    notifyListeners();
  }

  // ---- downloads
  void _saveDownloads() => _saveList('downloads', downloads);

  /// Title and download choices of a YouTube video, best quality first, audio last.
  Future<({String title, List<YtOption> options})> youTubeInfo(String url) async {
    final v = await _yt.videos.get(VideoId(youTubeId(url)!));
    final m = await _yt.videos.streams.getManifest(v.id);
    final options = <YtOption>[];
    final heights = m.videoOnly.map((s) => s.videoResolution.height).toSet().toList()..sort((a, b) => b - a);
    for (final h in heights) {
      final ext = youTubeExt(
          m.videoOnly.where((s) => s.videoResolution.height == h).map((s) => (s.container.name, s.videoCodec)),
          ios: Platform.isIOS);
      if (ext == null) continue;
      final (video, audio) = _ytPick(m, '$h', ext);
      if (video != null && audio != null) {
        options.add((label: qualityName(h), yt: '$h', ext: ext, bytes: video.size.totalBytes + audio.size.totalBytes));
      }
    }
    if (options.isEmpty && m.muxed.isNotEmpty) {
      options.add((label: '360p', yt: 'video', ext: 'mp4', bytes: m.muxed.withHighestBitrate().size.totalBytes));
    }
    final (audio, _) = _ytPick(m, 'audio', 'm4a');
    if (audio != null) options.add((label: 'Audio only (M4A)', yt: 'audio', ext: 'm4a', bytes: audio.size.totalBytes));
    return (title: v.title, options: options);
  }

  /// The stream(s) for a choice: (picture or whole file, separate sound to merge in or null).
  (StreamInfo?, StreamInfo?) _ytPick(StreamManifest m, String yt, String ext) {
    StreamInfo? best(Iterable<StreamInfo> l) => l.isEmpty ? null : l.withHighestBitrate();
    final mp4Audio = best(m.audioOnly.where((s) => s.container == StreamContainer.mp4));
    if (yt == 'audio') return (mp4Audio, null);
    if (yt == 'video') return (best(m.muxed), null);
    final h = int.parse(yt);
    final webm = ext == 'webm';
    final video = best(m.videoOnly.where((s) =>
        s.videoResolution.height == h &&
        (webm ? s.container == StreamContainer.webM : s.container == StreamContainer.mp4 && s.videoCodec.startsWith('avc1'))));
    final audio = webm ? best(m.audioOnly.where((s) => s.container == StreamContainer.webM)) : mp4Audio;
    return (video, audio);
  }

  /// Starts a download. Returns an error message, or null when it started.
  Future<String?> startDownload(String url,
      {String title = '', String referer = '', String? userAgent, String? yt, String? ext}) async {
    if (wifiOnly) {
      final c = await Connectivity().checkConnectivity();
      if (!c.contains(ConnectivityResult.wifi) && !c.contains(ConnectivityResult.ethernet)) {
        return 'Not on Wi-Fi. Turn off "Wi-Fi only" in Settings to use mobile data.';
      }
    }
    if (yt == null) url = cleanVideoUrl(url);
    if (downloads.any((d) => d.url == url && d.yt == yt && d.status == DlStatus.running)) return 'Already downloading this video.';
    final d = Download(
      id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      url: url,
      title: title.isEmpty ? 'Video' : title,
      path: '${downloadDir.path}/${fileNameFor(url, title, ext: ext ?? (yt == null ? null : yt == 'audio' ? 'm4a' : 'mp4'))}',
      referer: referer,
      yt: yt,
    );
    downloads.insert(0, d);
    _saveDownloads();
    notifyListeners();
    _run(d, userAgent);
    return null;
  }

  Future<void> retry(Download d) async {
    downloads.remove(d);
    _saveDownloads();
    final err = await startDownload(d.url, title: d.title, referer: d.referer, yt: d.yt, ext: d.path.split('.').last);
    if (err != null) {
      downloads.insert(0, d);
      notifyListeners();
    }
  }

  Future<void> _run(Download d, String? userAgent) async {
    d.token = CancelToken();
    var lastTick = DateTime(0);
    void progress(int r, int t) {
      d.received = r;
      d.total = t;
      final now = DateTime.now();
      if (now.difference(lastTick).inMilliseconds < 500) return;
      lastTick = now;
      notifyListeners();
      _notify(d);
    }

    try {
      if (d.yt != null) {
        await _runYouTube(d, progress);
      } else {
        await _dio.download(
          d.url,
          d.path,
          cancelToken: d.token,
          options: Options(headers: {
            if (d.referer.isNotEmpty) 'Referer': d.referer,
            'User-Agent': ?userAgent,
          }),
          onReceiveProgress: progress,
        );
      }
      d.status = DlStatus.done;
      d.received = await File(d.path).length();
      if (d.total <= 0) d.total = d.received;
      if (saveToGallery && d.yt != 'audio') {
        try {
          if (await Gal.requestPermission(toAlbum: true)) await Gal.putVideo(d.path, album: 'Video Downloader 360');
        } catch (e) {
          debugPrint('gallery save failed: $e');
        }
      }
    } catch (e) {
      d.status = d.token!.isCancelled ? DlStatus.canceled : DlStatus.failed;
      d.error = switch (e) {
        DioException(response: final r?) => 'Server said ${r.statusCode}',
        DioException() => 'Network error',
        RequestLimitExceededException() => 'The site is limiting requests. Try again later.',
        VideoUnplayableException() => 'This video can\'t be downloaded (private, age-restricted or members-only).',
        YoutubeExplodeException() => 'The site refused the download. Try again later.',
        _ => '$e',
      };
      _deleteFile(d.path);
    }
    d.token = null;
    _saveDownloads();
    notifyListeners();
    _notify(d);
  }

  Future<void> _runYouTube(Download d, void Function(int, int) progress) async {
    // Stream URLs expire, so resolve them when the download actually runs.
    final m = await _yt.videos.streams.getManifest(VideoId(youTubeId(d.url)!));
    final (main, sound) = _ytPick(m, d.yt!, d.path.split('.').last);
    if (main == null) throw const FormatException('This quality is no longer offered for this video.');
    final total = main.size.totalBytes + (sound?.size.totalBytes ?? 0);
    if (sound == null) {
      await _ytSave(d, main, d.path, 0, total, progress);
      return;
    }
    // HD: YouTube sends picture and sound separately; join them without re-encoding.
    final v = '${d.path}.video', a = '${d.path}.audio';
    try {
      await _ytSave(d, main, v, 0, total, progress);
      await _ytSave(d, sound, a, main.size.totalBytes, total, progress);
      final session = await FFmpegKit.executeWithArguments(
          ['-y', '-i', v, '-i', a, '-map', '0:v:0', '-map', '1:a:0', '-c', 'copy', d.path]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        throw const FormatException('Could not join picture and sound.');
      }
    } finally {
      _deleteFile(v);
      _deleteFile(a);
    }
  }

  Future<void> _ytSave(Download d, StreamInfo s, String path, int done, int total, void Function(int, int) progress) async {
    final out = File(path).openWrite();
    var got = done;
    try {
      await for (final chunk in _yt.videos.streams.get(s)) {
        if (d.token!.isCancelled) throw StateError('canceled');
        out.add(chunk);
        got += chunk.length;
        progress(got, total);
      }
    } finally {
      await out.close();
    }
  }

  void cancel(Download d) => d.token?.cancel();

  void remove(Download d) {
    d.token?.cancel();
    _deleteFile(d.path);
    _notes.cancel(id: d.id);
    downloads.remove(d);
    _saveDownloads();
    notifyListeners();
  }

  void _deleteFile(String path) {
    final f = File(path);
    if (f.existsSync()) f.deleteSync();
  }

  void _notify(Download d) {
    if (d.status == DlStatus.canceled) {
      _notes.cancel(id: d.id);
      return;
    }
    final running = d.status == DlStatus.running;
    // iOS has no progress notifications; only tell it when the download ends.
    if (Platform.isIOS && running) return;
    final pct = ((d.progress ?? 0) * 100).round();
    _notes.show(
      id: d.id,
      title: switch (d.status) {
        DlStatus.done => 'Download complete',
        DlStatus.failed => 'Download failed',
        _ => 'Downloading… ${d.total > 0 ? '$pct%' : fmtBytes(d.received)}',
      },
      body: d.title,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails('downloads', 'Downloads',
            channelDescription: 'Download progress',
            importance: running ? Importance.low : Importance.defaultImportance,
            onlyAlertOnce: true,
            ongoing: running,
            showProgress: running,
            maxProgress: 100,
            progress: pct,
            indeterminate: running && d.total <= 0),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }
}

final app = AppState();
