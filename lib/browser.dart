import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'core.dart';
import 'main.dart';
import 'settings.dart';

/// (name, start URL, colour). Plain coloured tiles, no brand logos.
const sites = [
  ('Instagram', 'https://www.instagram.com', Color(0xFFE1306C)),
  ('Facebook', 'https://m.facebook.com/watch', Color(0xFF1877F2)),
  ('TikTok', 'https://www.tiktok.com', Color(0xFF111111)),
  ('X', 'https://x.com', Color(0xFF14171A)),
  ('Reddit', 'https://www.reddit.com', Color(0xFFFF4500)),
  ('Pinterest', 'https://www.pinterest.com', Color(0xFFE60023)),
  ('Vimeo', 'https://vimeo.com/watch', Color(0xFF1AB7EA)),
  ('Dailymotion', 'https://www.dailymotion.com', Color(0xFF0066DC)),
  ('Tumblr', 'https://www.tumblr.com', Color(0xFF36465D)),
  ('LinkedIn', 'https://www.linkedin.com', Color(0xFF0A66C2)),
  ('Twitch', 'https://www.twitch.tv', Color(0xFF9146FF)),
  ('Imgur', 'https://imgur.com', Color(0xFF1BB76E)),
  ('Bilibili', 'https://www.bilibili.tv', Color(0xFF00A1D6)),
  ('Rumble', 'https://rumble.com', Color(0xFF85C742)),
  ('TED', 'https://www.ted.com/talks', Color(0xFFE62B1E)),
  ('9GAG', 'https://9gag.com', Color(0xFF222222)),
  ('VK', 'https://m.vk.com/video', Color(0xFF0077FF)),
  ('Streamable', 'https://streamable.com', Color(0xFF0F90FA)),
  ('Snapchat', 'https://www.snapchat.com/spotlight', Color(0xFFE6D800)),
  ('Likee', 'https://likee.video', Color(0xFFFF3D71)),
];

const _desktopUA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

// Reports <video> sources and video-looking network resources every 2 s.
const _scanJs = r'''
(function(){
  function scan(){
    var out=[];
    document.querySelectorAll('video, video source').forEach(function(v){
      var s=v.currentSrc||v.src; if(s && s.indexOf('blob:')!==0) out.push(s);
    });
    document.querySelectorAll('meta[property^="og:video"], meta[name="twitter:player:stream"]').forEach(function(m){
      if(m.content) out.push(m.content);
    });
    (performance.getEntriesByType('resource')||[]).forEach(function(e){
      if(/\.(mp4|webm|mov|m4v|3gp|mkv)(\?|$)|mime(_type)?=video/i.test(e.name)) out.push(e.name);
    });
    if(out.length) VidGrab.postMessage(JSON.stringify(out));
  }
  if(!window.__vg){ window.__vg=setInterval(scan,2000); }
  scan();
})();
''';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});
  @override
  State<BrowserScreen> createState() => BrowserScreenState();
}

class BrowserScreenState extends State<BrowserScreen> {
  late final WebViewController _web;
  final _input = TextEditingController();
  final _found = <String>{};
  bool _browsing = false;
  int _progress = 100;
  String _url = '', _title = '';
  String? _mobileUA;
  // Set when the user pasted a link: download the first video found without asking.
  // Armed on the next page start so a video from the previous page is never picked.
  bool _grabNext = false;
  Timer? _grab;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'VidGrab',
        onMessageReceived: (m) {
          final urls = (jsonDecode(m.message) as List).cast<String>().where(isVideoUrl).map(cleanVideoUrl);
          final fresh = urls.where((u) => !_found.contains(u)).toList();
          if (fresh.isEmpty || !mounted) return;
          setState(() => _found.addAll(fresh));
          if (_grab?.isActive ?? false) {
            _grab!.cancel();
            _startDownload(fresh.first, title: _title, referer: _url);
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            if (app.blockAds && isAdUrl(r.url)) return NavigationDecision.prevent;
            if (isVideoUrl(r.url)) {
              setState(() => _found.add(cleanVideoUrl(r.url)));
              _showFound();
              return NavigationDecision.prevent;
            }
            final scheme = Uri.tryParse(r.url)?.scheme ?? '';
            if (scheme != 'http' && scheme != 'https' && scheme != 'about' && scheme != 'data') {
              launchUrl(Uri.parse(r.url), mode: LaunchMode.externalApplication).catchError((_) => false);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (url) => setState(() {
            _url = url;
            _input.text = url;
            _found.clear();
            if (_grabNext) {
              _grabNext = false;
              _grab = Timer(const Duration(seconds: 25), () {
                if (mounted) _toast('Couldn\'t find the video automatically. Press play on it, then tap Download.');
              });
            }
          }),
          onUrlChange: (c) {
            // Single-page sites (Instagram, TikTok) change URL without reloading.
            if (c.url == null || c.url == _url) return;
            setState(() {
              _url = _input.text = c.url!;
              _found.clear();
            });
            _web.runJavaScript('performance.clearResourceTimings && performance.clearResourceTimings()');
          },
          onProgress: (p) => setState(() => _progress = p),
          onPageFinished: (url) async {
            await _web.runJavaScript(_scanJs).catchError((_) {});
            _title = await _web.getTitle() ?? '';
            app.addHistory(_title, url);
            if (mounted) setState(() {});
          },
        ),
      );
    _web.getUserAgent().then((ua) {
      _mobileUA = ua;
      if (app.desktopSite) _web.setUserAgent(_desktopUA);
    });
  }

  /// Opens [input] (a link or search words). With [grab], a pasted link downloads its video straight away.
  void load(String input, {bool grab = false}) {
    final url = toUrl(input, app.engine);
    FocusManager.instance.primaryFocus?.unfocus();
    if (isVideoUrl(url)) {
      // A direct video link: download it straight away.
      _startDownload(url, title: Uri.parse(url).pathSegments.lastOrNull ?? 'Video', referer: '');
      return;
    }
    if (grab && youTubeId(url) != null) {
      _showYouTube(url);
      return;
    }
    _grab?.cancel();
    _grabNext = grab && !searchEngines.values.any(url.startsWith);
    if (_grabNext) _toast('Looking for the video…');
    setState(() => _browsing = true);
    _web.loadRequest(Uri.parse(url));
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  /// Handles the system back button. Returns true when it was consumed.
  Future<bool> goBack() async {
    if (!_browsing) return false;
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else {
      _goHome();
    }
    return true;
  }

  void _goHome() => setState(() {
    _grab?.cancel();
    _grabNext = false;
    _browsing = false;
    _found.clear();
    _input.clear();
    _web.loadRequest(Uri.parse('about:blank'));
  });

  Future<void> _startDownload(String url, {required String title, required String referer, String? yt, String? ext}) async {
    final ua = app.desktopSite ? _desktopUA : _mobileUA;
    final err = await app.startDownload(url, title: title, referer: referer, userAgent: ua, yt: yt, ext: ext);
    if (mounted) _toast(err ?? 'Download started. Check the Downloads tab.');
  }

  /// Quality choices for a pasted YouTube link.
  void _showYouTube(String url) {
    final info = app.youTubeInfo(url)..ignore(); // errors are shown by the sheet
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => QualitySheet(
        info: info,
        onPick: (title, o) {
          Navigator.pop(c);
          _startDownload(url, title: title, referer: '', yt: o.yt, ext: o.ext);
        },
      ),
    );
  }

  void _showFound() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) {
        final list = _found.toList().reversed.toList();
        if (list.isEmpty) {
          return const SafeArea(
            minimum: EdgeInsets.fromLTRB(24, 0, 24, 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.search_off_rounded, size: 48),
                SizedBox(height: 12),
                Text('No video found yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                SizedBox(height: 8),
                Text('Open a post and press play. When Video Downloader 360 spots the video, this button turns red.', textAlign: TextAlign.center),
              ],
            ),
          );
        }
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  '${list.length} video${list.length == 1 ? '' : 's'} found',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              for (final (i, u) in list.indexed)
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.movie_rounded)),
                  title: Text(_title.isEmpty ? 'Video ${i + 1}' : '$_title (${i + 1})', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text([?guessQuality(u), Uri.parse(u).host].join(' · '), maxLines: 1),
                  trailing: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: () {
                      Navigator.pop(c);
                      _startDownload(u, title: _title, referer: _url);
                    },
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Get'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _menu(String v) async {
    switch (v) {
      case 'home':
        _goHome();
      case 'bookmark':
        app.toggleBookmark(_title, _url);
      case 'history':
        _openList(history: true);
      case 'bookmarks':
        _openList(history: false);
      case 'desktop':
        app.set('desktopSite', !app.desktopSite);
        await _web.setUserAgent(app.desktopSite ? _desktopUA : _mobileUA);
        if (_browsing) _web.reload();
      case 'sharePage':
        SharePlus.instance.share(ShareParams(uri: Uri.parse(_url)));
      case 'shareApp':
        shareApp();
      case 'settings':
        _openSettings();
    }
  }

  Future<void> _openList({required bool history}) async {
    final url = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => VisitsScreen(history: history)));
    if (url != null) load(url);
  }

  void _openSettings() => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          titleSpacing: _browsing ? 0 : null,
          leading: _browsing ? IconButton(tooltip: 'Home', icon: const Icon(Icons.home_rounded), onPressed: _goHome) : null,
          title: _browsing
              ? _UrlField(controller: _input, onSubmit: (v) => load(v, grab: true), compact: true)
              : const FittedBox(fit: BoxFit.scaleDown, child: Text('Video Downloader 360', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 26))),
          actions: [
            if (_browsing) IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh_rounded), onPressed: _web.reload),
            if (!_browsing) IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: _openSettings),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => [
                if (_browsing)
                  const PopupMenuItem(
                    value: 'home',
                    child: ListTile(leading: Icon(Icons.home_outlined), title: Text('Home')),
                  ),
                if (_browsing)
                  PopupMenuItem(
                    value: 'bookmark',
                    child: ListTile(
                      leading: Icon(app.isBookmarked(_url) ? Icons.bookmark_rounded : Icons.bookmark_add_outlined),
                      title: Text(app.isBookmarked(_url) ? 'Remove bookmark' : 'Bookmark page'),
                    ),
                  ),
                const PopupMenuItem(
                  value: 'history',
                  child: ListTile(leading: Icon(Icons.history_rounded), title: Text('History')),
                ),
                const PopupMenuItem(
                  value: 'bookmarks',
                  child: ListTile(leading: Icon(Icons.bookmarks_outlined), title: Text('Bookmarks')),
                ),
                CheckedPopupMenuItem(value: 'desktop', checked: app.desktopSite, child: const Text('Desktop site')),
                if (_browsing)
                  const PopupMenuItem(
                    value: 'sharePage',
                    child: ListTile(leading: Icon(Icons.link_rounded), title: Text('Share page link')),
                  ),
                const PopupMenuItem(
                  value: 'shareApp',
                  child: ListTile(leading: Icon(Icons.share_outlined), title: Text('Share Video Downloader 360')),
                ),
                const PopupMenuItem(
                  value: 'settings',
                  child: ListTile(leading: Icon(Icons.settings_outlined), title: Text('Settings')),
                ),
              ],
            ),
          ],
          bottom: _browsing && _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(value: _progress / 100, minHeight: 3),
                )
              : null,
        ),
        body: IndexedStack(
          index: _browsing ? 1 : 0,
          children: [
            pageBody(_StartPage(input: _input, onOpen: load, onPaste: (v) => load(v, grab: true))),
            pageBody(WebViewWidget(controller: _web), wide: true),
          ],
        ),
        floatingActionButton: _browsing
            ? FloatingActionButton.extended(
                onPressed: _showFound,
                backgroundColor: _found.isEmpty ? cs.surfaceContainerHighest : accent,
                foregroundColor: _found.isEmpty ? cs.onSurfaceVariant : Colors.white,
                icon: Badge(
                  isLabelVisible: _found.isNotEmpty,
                  backgroundColor: Colors.white,
                  textColor: accent,
                  label: Text('${_found.length}'),
                  child: const Icon(Icons.download_rounded),
                ),
                label: Text(_found.isEmpty ? 'Looking…' : 'Download'),
              )
            : null,
      ),
    );
  }
}

class _UrlField extends StatefulWidget {
  const _UrlField({required this.controller, required this.onSubmit, this.compact = false});
  final TextEditingController controller;
  final void Function(String) onSubmit;
  final bool compact;
  @override
  State<_UrlField> createState() => _UrlFieldState();
}

class _UrlFieldState extends State<_UrlField> {
  // Previous and current text, tracked for every change (typed or set by the browser).
  late String _prev = widget.controller.text, _cur = _prev;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_track);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_track);
    super.dispose();
  }

  void _track() {
    final t = widget.controller.text;
    if (t == _cur) return;
    _prev = _cur;
    _cur = t;
  }

  void _submit(String v) => v.trim().isEmpty ? null : widget.onSubmit(v.trim());

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Copy a video link first, then tap Paste.'), behavior: SnackBarBehavior.floating));
      return;
    }
    widget.controller.text = text;
    _submit(text);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = widget.controller;
    return TextField(
      controller: c,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      autocorrect: false,
      onSubmitted: _submit,
      onChanged: (v) {
        // A whole link arriving at once means it was pasted: start right away.
        if (insertedLength(_prev, v) > 8 && RegExp(r'^\s*https?://\S+\s*$').hasMatch(v)) _submit(v);
      },
      onTap: () => c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length),
      decoration: InputDecoration(
        hintText: 'Paste a video link or search',
        isDense: widget.compact,
        filled: true,
        fillColor: widget.compact ? cs.surfaceContainerHigh : cs.surface,
        prefixIcon: IconButton(tooltip: 'Paste link', icon: const Icon(Icons.content_paste_rounded), onPressed: _paste),
        suffixIcon: widget.compact
            ? null
            : Padding(
                padding: const EdgeInsets.all(6),
                child: IconButton.filled(tooltip: 'Download', icon: const Icon(Icons.download_rounded), onPressed: () => _submit(c.text)),
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
        contentPadding: EdgeInsets.symmetric(vertical: widget.compact ? 10 : 18),
      ),
    );
  }
}

class _StartPage extends StatelessWidget {
  const _StartPage({required this.input, required this.onOpen, required this.onPaste});
  final TextEditingController input;
  final void Function(String) onOpen, onPaste;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [brand, Color(0xFF8E5BFF), accent],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Save videos\nin 3 taps',
                style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, height: 1.1),
              ),
              const SizedBox(height: 14),
              for (final (i, s) in ['Copy a video link', 'Tap Paste below', 'Pick a quality, done!'].indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.white,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(fontSize: 12, color: brand, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(s, style: const TextStyle(color: Colors.white, fontSize: 15)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _UrlField(controller: input, onSubmit: onPaste),
        const SizedBox(height: 20),
        Text('Popular sites', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Card(
          child: GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(8),
            childAspectRatio: .85,
            children: [
              for (final (name, url, color) in sites)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onOpen(url),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
                        child: Text(
                          name.length <= 3 ? name : name[0],
                          style: TextStyle(
                            color: color.computeLuminance() > .5 ? Colors.black : Colors.white,
                            fontSize: name.length <= 3 ? 17 : 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HowToScreen())),
              icon: const Icon(Icons.lightbulb_outline_rounded),
              label: const Text('How to download'),
            ),
            TextButton.icon(onPressed: sendFeedback, icon: const Icon(Icons.feedback_outlined), label: const Text('Feedback')),
          ],
        ),
      ],
    );
  }
}

/// The quality list shown for a pasted link that offers several qualities.
class QualitySheet extends StatelessWidget {
  const QualitySheet({super.key, required this.info, required this.onPick});
  final Future<({String title, List<YtOption> options})> info;
  final void Function(String title, YtOption option) onPick;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: FutureBuilder(
        future: info,
        builder: (c, snap) {
          if (snap.hasError) {
            return const ListTile(
              leading: Icon(Icons.error_outline_rounded),
              title: Text('Couldn\'t get this video'),
              subtitle: Text('The video may be private or age-restricted, or the site is busy. Try again in a minute.'),
            );
          }
          final i = snap.data;
          if (i == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3)),
                  SizedBox(width: 16),
                  Text('Getting video info…'),
                ],
              ),
            );
          }
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .7),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    i.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text('Choose a quality', style: Theme.of(context).textTheme.bodySmall),
                ),
                if (i.options.isEmpty)
                  const ListTile(leading: Icon(Icons.block_rounded), title: Text('No downloadable quality for this video')),
                for (final o in i.options)
                  ListTile(
                    leading: CircleAvatar(child: Icon(o.yt == 'audio' ? Icons.music_note_rounded : Icons.movie_rounded)),
                    title: Text(o.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${o.ext.toUpperCase()} · ${fmtBytes(o.bytes)}'),
                    trailing: const Icon(Icons.download_rounded),
                    onTap: () => onPick(i.title, o),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
