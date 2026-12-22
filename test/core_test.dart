import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vidgrab/core.dart';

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
    expect(toUrl('Watch this! https://vm.tiktok.com/abc/', 'Google'), 'https://vm.tiktok.com/abc/');
    expect(toUrl('site.com/?u=https://x.com', 'Google'), 'https://site.com/?u=https://x.com');
    expect(toUrl('cats', 'Nope'), 'https://www.google.com/search?q=cats');
  });

  test('fileNameFor and isAdUrl', () {
    expect(fileNameFor('https://a.com/v.webm', 'My: video!'), matches(RegExp(r'^My video_\d+\.webm$')));
    expect(fileNameFor('https://a.com/v?x', ''), matches(RegExp(r'^video_\d+\.mp4$')));
    expect(isAdUrl('https://ads.doubleclick.net/x'), isTrue);
    expect(isAdUrl('https://www.instagram.com'), isFalse);
    expect(fmtBytes(1536), '1.5 KB');
  });

  test('YouTube links are blocked', () {
    expect(isYouTubeUrl('https://www.youtube.com/watch?v=jNQXAC9IVRw&t=5s'), isTrue);
    expect(isYouTubeUrl('https://m.youtube.com/watch?v=jNQXAC9IVRw'), isTrue);
    expect(isYouTubeUrl('https://music.youtube.com/watch?v=jNQXAC9IVRw'), isTrue);
    expect(isYouTubeUrl('https://youtu.be/jNQXAC9IVRw?si=abc'), isTrue);
    expect(isYouTubeUrl('https://youtube.com/shorts/jNQXAC9IVRw?si=abc'), isTrue);
    expect(isYouTubeUrl(' https://www.YouTube.com/ '), isTrue);
    expect(isYouTubeUrl('https://rr1.googlevideo.com/videoplayback'), isTrue);
    expect(isYouTubeUrl('https://notyoutube.com/watch?v=jNQXAC9IVRw'), isFalse);
    expect(isYouTubeUrl('https://www.instagram.com/reel/abc'), isFalse);
    expect(isYouTubeUrl('not a url'), isFalse);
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

  test('guessQuality', () {
    expect(guessQuality('https://cdn.x/v/clip_720p.mp4'), '720p');
    expect(guessQuality('https://cdn.x/1280x720/v.mp4'), '720p');
    expect(guessQuality('https://cdn.x/v/2024/v.mp4'), isNull);
  });
}
