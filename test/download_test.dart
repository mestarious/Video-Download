import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vidgrab/core.dart';

/// Downloads from a small local web server, with the phone-only plugins stubbed.
void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late HttpServer server;
  late String base;
  var asked = <String, String?>{};

  setUpAll(() async {
    HttpOverrides.global = null; // the test binding blocks real requests
    final tmp = Directory.systemTemp.createTempSync('vidgrab');
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    messenger.setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), (c) async => c.method == 'initialize' ? true : null);
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    SharedPreferences.setMockInitialValues({'saveToGallery': false});
    await app.init();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}';
    server.listen((r) async {
      asked = {for (final h in ['cookie', 'referer', 'user-agent']) h: r.headers.value(h)};
      switch (r.uri.path) {
        case '/ok.mp4':
          r.response.headers.contentType = ContentType('video', 'mp4');
          r.response.add(List.filled(5000, 7));
        case '/login.mp4':
          r.response.headers.contentType = ContentType.html;
          r.response.write('<html>Log in</html>');
        case '/slow.mp4':
          r.response.contentLength = 1000;
          r.response.add(List.filled(10, 7));
          await r.response.flush();
          return; // never finishes
        case '/empty.mp4':
          break;
        default:
          r.response.statusCode = 403;
      }
      await r.response.close();
    });
  });
  tearDownAll(() => server.close(force: true));

  Future<Download> settle(Download d) async {
    for (var i = 0; i < 100 && d.status == DlStatus.running; i++) {
      await Future.delayed(const Duration(milliseconds: 20));
    }
    return d;
  }

  Future<Download> get(String path) async {
    expect(await app.startDownload('$base$path', title: 'Clip', referer: 'https://site.com/p', userAgent: 'Phone', cookies: 'a=1'), isNull);
    return settle(app.downloads.first);
  }

  test('saves the file and sends the page\'s headers', () async {
    final d = await get('/ok.mp4');
    expect(d.status, DlStatus.done);
    expect(File(d.path).lengthSync(), 5000);
    expect(asked, {'cookie': 'a=1', 'referer': 'https://site.com/p', 'user-agent': 'Phone'});
    expect(d.toJson().toString(), isNot(contains('a=1'))); // cookies stay out of storage
  });

  test('a web page, an empty file or a refusal is a failure, not a video', () async {
    for (final (path, error) in [('/login.mp4', 'web page'), ('/empty.mp4', 'empty'), ('/no.mp4', '403')]) {
      final d = await get(path);
      expect(d.status, DlStatus.failed, reason: path);
      expect(d.error, contains(error));
      expect(File(d.path).existsSync(), isFalse);
    }
  });

  test('cancel stops the download and leaves no file', () async {
    expect(await app.startDownload('$base/slow.mp4'), isNull);
    final d = app.downloads.first;
    await Future.delayed(const Duration(milliseconds: 200));
    app.cancel(d);
    expect((await settle(d)).status, DlStatus.canceled);
    expect(File(d.path).existsSync(), isFalse);
  });

  test('retry replaces the entry and keeps the headers; a blocked retry says why', () async {
    final d = await get('/no.mp4');
    final count = app.downloads.length;
    await app.retry(d);
    expect(app.downloads.length, count);
    expect(app.downloads, isNot(contains(d)));
    await settle(app.downloads.first);
    expect(asked['user-agent'], 'Phone');
    final yt = Download(id: 1, url: 'https://youtu.be/x', title: 'Old', path: '/x.mp4', referer: '', status: DlStatus.canceled);
    app.downloads.insert(0, yt);
    await app.retry(yt);
    expect(app.downloads, contains(yt));
    expect(yt.error, youTubeNotSupported);
  });
}
