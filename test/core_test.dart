import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vidgrab/core.dart';
import 'package:vidgrab/vpn.dart';

void main() {
  test('isVideoUrl', () {
    expect(isVideoUrl('https://cdn.x.com/a/b.mp4'), isTrue);
    expect(isVideoUrl('https://cdn.x.com/a/b.MP4?sig=1'), isTrue);
    expect(isVideoUrl('https://v.tiktok.com/x?mime_type=video_mp4'), isTrue);
    expect(isVideoUrl('https://x.com/a/playlist.m3u8'), isFalse);
    expect(isVideoUrl('blob:https://x.com/123'), isFalse);
    expect(isVideoUrl('https://x.com/page.html'), isFalse);
    expect(isVideoUrl('not a url'), isFalse);
    expect(isVideoUrl('https://rr1.googlevideo.com/videoplayback?mime=video%2Fmp4&range=0-999'), isFalse);
  });

  test('cleanVideoUrl drops byte ranges only', () {
    expect(cleanVideoUrl('https://f.cdn/v.mp4?oh=1&bytestart=0&byteend=999'), 'https://f.cdn/v.mp4?oh=1');
    expect(cleanVideoUrl('https://f.cdn/v.mp4?bytestart=0'), 'https://f.cdn/v.mp4');
    expect(cleanVideoUrl('https://f.cdn/v.mp4?a=1'), 'https://f.cdn/v.mp4?a=1');
    expect(cleanVideoUrl('https://f.cdn/v.mp4?bytestart=0&a=%2F'), 'https://f.cdn/v.mp4?a=%2F');
  });

  test('toUrl', () {
    expect(toUrl('instagram.com', 'Google'), 'https://instagram.com');
    expect(toUrl(' https://x.com/a ', 'Google'), 'https://x.com/a');
    expect(toUrl('funny cats', 'Bing'), 'https://www.bing.com/search?q=funny+cats');
    expect(toUrl('cats', 'Nope'), 'https://www.google.com/search?q=cats');
  });

  test('fileNameFor and isAdUrl', () {
    expect(fileNameFor('https://a.com/v.webm', 'My: video!'), matches(RegExp(r'^My video_\d+\.webm$')));
    expect(fileNameFor('https://a.com/v?x', ''), matches(RegExp(r'^video_\d+\.mp4$')));
    expect(isAdUrl('https://ads.doubleclick.net/x'), isTrue);
    expect(isAdUrl('https://www.instagram.com'), isFalse);
    expect(fmtBytes(1536), '1.5 KB');
  });

  test('wgEndpointHost', () {
    const ok = '[Interface]\nPrivateKey = abc=\nAddress = 10.2.0.2/32\n\n[Peer]\nPublicKey = x=\nEndpoint = 1.2.3.4:51820\n';
    expect(wgEndpointHost(ok), '1.2.3.4');
    expect(wgEndpointHost(ok.replaceFirst('1.2.3.4', 'nl.vpn.example')), 'nl.vpn.example');
    expect(wgEndpointHost(ok.replaceFirst('1.2.3.4', '[2001:db8::1]')), '2001:db8::1');
    expect(wgEndpointHost(ok.replaceFirst('PrivateKey = abc=', '')), isNull);
    expect(wgEndpointHost(ok.replaceFirst(RegExp(r'Endpoint.*'), '')), isNull);
    expect(wgEndpointHost('hello'), isNull);
    expect(wgEndpointHost(ok.replaceFirst('1.2.3.4', '[abc')), isNull); // used to throw
    expect(wgEndpointHost(ok.replaceFirst(':51820', '')), isNull);
  });

  test('youTubeId', () {
    expect(youTubeId('https://www.youtube.com/watch?v=jNQXAC9IVRw&t=5s'), 'jNQXAC9IVRw');
    expect(youTubeId('https://m.youtube.com/watch?v=jNQXAC9IVRw'), 'jNQXAC9IVRw');
    expect(youTubeId('https://youtu.be/jNQXAC9IVRw?si=abc'), 'jNQXAC9IVRw');
    expect(youTubeId('https://youtube.com/shorts/jNQXAC9IVRw?si=abc'), 'jNQXAC9IVRw');
    expect(youTubeId('https://www.youtube.com/live/jNQXAC9IVRw'), 'jNQXAC9IVRw');
    expect(youTubeId('https://www.youtube.com/'), isNull);
    expect(youTubeId('https://www.youtube.com/@channel'), isNull);
    expect(youTubeId('https://notyoutube.com/watch?v=jNQXAC9IVRw'), isNull);
    expect(fileNameFor('https://youtu.be/x', 'Song', ext: 'm4a'), endsWith('.m4a'));
  });

  test('insertedLength', () {
    expect(insertedLength('', 'https://youtu.be/abc'), 20);
    expect(insertedLength('https://x.com/a', 'https://x.com/ab'), 1);
    expect(insertedLength('https://x.com/a', 'https://youtu.be/jNQXAC9IVRw'), greaterThan(8));
    expect(insertedLength('abc', 'ab'), 0);
  });

  test('saved downloads follow the current folder (iOS moves it on updates)', () {
    final d = Download(id: 1, url: 'u', title: 't', path: '/old/container/VidGrab/clip_1.mp4', referer: '');
    final back = Download.fromJson(d.toJson(), Directory('/new/container/VidGrab'));
    expect(back.path, '/new/container/VidGrab/clip_1.mp4');
  });
}
