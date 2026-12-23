import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import 'core.dart';
import 'main.dart';

Widget _empty(BuildContext context, IconData icon, String title, String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 72, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
        ]),
      ),
    );

Future<bool> _confirmDelete(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete video?'),
        content: Text('"$name" will be removed from Video Downloader 360.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    ) ??
    false;

// ---------------------------------------------------------------- in-progress / failed

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Downloads', style: TextStyle(fontWeight: FontWeight.w800))),
        body: pageBody(ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            final items = app.downloads.where((d) => d.status != DlStatus.done).toList();
            if (items.isEmpty) {
              return _empty(context, Icons.downloading_rounded, 'Nothing downloading',
                  'Videos you download show their progress here. Finished ones move to your Library.');
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _DownloadCard(items[i]),
            );
          },
        )),
      );
}

class _DownloadCard extends StatelessWidget {
  const _DownloadCard(this.d);
  final Download d;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final running = d.status == DlStatus.running;
    final status = switch (d.status) {
      DlStatus.running => d.total > 0
          ? '${fmtBytes(d.received)} of ${fmtBytes(d.total)} · ${((d.progress ?? 0) * 100).round()}%'
          : '${fmtBytes(d.received)} downloaded',
      DlStatus.failed => 'Failed${d.error != null ? ': ${d.error}' : ''}',
      DlStatus.canceled => 'Canceled',
      DlStatus.done => 'Done',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(running ? Icons.downloading_rounded : Icons.error_outline_rounded, color: running ? cs.primary : cs.error),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(status, maxLines: 2, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            if (running)
              IconButton(tooltip: 'Cancel', icon: const Icon(Icons.close_rounded), onPressed: () => app.cancel(d))
            else ...[
              IconButton(tooltip: 'Retry', icon: const Icon(Icons.refresh_rounded), onPressed: () => app.retry(d)),
              IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => app.remove(d)),
            ],
          ]),
          if (running)
            Padding(
              padding: const EdgeInsets.fromLTRB(36, 10, 8, 0),
              child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: d.progress, minHeight: 6)),
            ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- finished videos

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Library', style: TextStyle(fontWeight: FontWeight.w800))),
        body: pageBody(ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            final items = app.downloads.where((d) => d.status == DlStatus.done).toList();
            if (items.isEmpty) {
              return _empty(context, Icons.video_library_outlined, 'No videos yet', 'Your downloaded videos will appear here, ready to watch offline.');
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final d = items[i];
                final missing = !File(d.path).existsSync();
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                    leading: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(14)),
                      child: Icon(missing ? Icons.broken_image_outlined : d.isAudio ? Icons.music_note_rounded : Icons.play_arrow_rounded, size: 32),
                    ),
                    title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(missing ? 'File was deleted' : '${fmtBytes(d.received)} · ${MaterialLocalizations.of(context).formatShortDate(d.created)}'),
                    onTap: missing ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(d))),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'share') {
                          SharePlus.instance.share(ShareParams(files: [XFile(d.path)]));
                        } else if (v == 'link') {
                          SharePlus.instance.share(ShareParams(text: d.referer.isNotEmpty ? d.referer : d.url));
                        } else if (await _confirmDelete(context, d.title)) {
                          app.remove(d);
                        }
                      },
                      itemBuilder: (_) => [
                        if (!missing) const PopupMenuItem(value: 'share', child: ListTile(leading: Icon(Icons.share_outlined), title: Text('Share video'))),
                        const PopupMenuItem(value: 'link', child: ListTile(leading: Icon(Icons.link_rounded), title: Text('Share source link'))),
                        const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline_rounded), title: Text('Delete'))),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        )),
      );
}

// ---------------------------------------------------------------- player

class PlayerScreen extends StatefulWidget {
  const PlayerScreen(this.d, {super.key});
  final Download d;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.d.path));
  bool _controls = true;
  String? _error;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (mounted) setState(() {});
    });
    _c.initialize().then((_) {
      if (!mounted) return; // closed before the video loaded; the controller is already disposed
      _c.play();
      _autoHide();
    }).catchError((e) {
      if (mounted) setState(() => _error = 'This video can\'t be played on this device.');
    });
  }

  void _autoHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && _c.value.isPlaying) setState(() => _controls = false);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    _c.dispose();
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  String _t(Duration d) =>
      '${d.inHours > 0 ? '${d.inHours}:' : ''}${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  void _seek(int s) => _c.seekTo(_c.value.position + Duration(seconds: s));

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _controls
          ? AppBar(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              title: Text(widget.d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: [
                IconButton(
                  tooltip: 'Rotate',
                  icon: const Icon(Icons.screen_rotation_rounded),
                  onPressed: () {
                    final landscape = MediaQuery.of(context).orientation == Orientation.landscape;
                    SystemChrome.setPreferredOrientations(landscape
                        ? [DeviceOrientation.portraitUp]
                        : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
                  },
                ),
              ],
            )
          : null,
      extendBodyBehindAppBar: true,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _controls = !_controls);
          if (_controls) _autoHide();
        },
        child: Stack(alignment: Alignment.center, children: [
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.white))
          else if (v.isInitialized && widget.d.isAudio)
            const Icon(Icons.music_note_rounded, size: 120, color: Colors.white54)
          else if (v.isInitialized)
            AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_c))
          else
            const CircularProgressIndicator(),
          if (_controls && v.isInitialized) ...[
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(iconSize: 40, color: Colors.white, tooltip: 'Back 10 s', icon: const Icon(Icons.replay_10_rounded), onPressed: () => _seek(-10)),
              const SizedBox(width: 24),
              IconButton.filled(
                iconSize: 48,
                tooltip: v.isPlaying ? 'Pause' : 'Play',
                icon: Icon(v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                onPressed: () {
                  v.isPlaying ? _c.pause() : _c.play();
                  _autoHide();
                },
              ),
              const SizedBox(width: 24),
              IconButton(iconSize: 40, color: Colors.white, tooltip: 'Forward 10 s', icon: const Icon(Icons.forward_10_rounded), onPressed: () => _seek(10)),
            ]),
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: SafeArea(
                child: Row(children: [
                  Text(_t(v.position), style: const TextStyle(color: Colors.white)),
                  Expanded(
                    child: Slider(
                      value: v.position.inMilliseconds.clamp(0, v.duration.inMilliseconds).toDouble(),
                      max: v.duration.inMilliseconds.toDouble().clamp(1, double.infinity),
                      onChanged: (x) => _c.seekTo(Duration(milliseconds: x.round())),
                    ),
                  ),
                  Text(_t(v.duration), style: const TextStyle(color: Colors.white)),
                ]),
              ),
            ),
          ],
          // Fills the screen, so the video stays centred in any orientation, and keeps the bar icons light over the
          // black player, also while the controls are hidden.
          const AnnotatedRegion(
            value: SystemUiOverlayStyle(
                statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark, systemNavigationBarIconBrightness: Brightness.light),
            child: SizedBox.expand(),
          ),
        ]),
      ),
    );
  }
}
