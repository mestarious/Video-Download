import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'browser.dart';
import 'core.dart';
import 'library.dart';

const brand = Color(0xFF5B4BFF);
const accent = Color(0xFFFF6B6B);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await app.init();
  runApp(const VidGrabApp());
}

ThemeData appTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b, primary: b == Brightness.light ? brand : null);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: b == Brightness.light ? const Color(0xFFF5F5FB) : null,
    cardTheme: CardThemeData(
        elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    appBarTheme: const AppBarTheme(centerTitle: false, scrolledUnderElevation: 0),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
    ),
  );
}

class VidGrabApp extends StatelessWidget {
  const VidGrabApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Video Downloader 360',
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        home: ListenableBuilder(
          listenable: app,
          builder: (_, _) => app.onboarded ? const Shell() : const Onboarding(),
        ),
      );
}

// ---------------------------------------------------------------- onboarding

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _pc = PageController();
  int _page = 0;

  static const _pages = [
    (Icons.content_paste_rounded, 'Paste a link', 'Copy a video link from Instagram, TikTok, Facebook, X and more, then tap Paste. Video Downloader 360 finds the video and downloads it for you. YouTube links aren\'t supported.'),
    (Icons.travel_explore_rounded, 'Or browse', 'Open a site inside Video Downloader 360 and play a video. The download button lights up when a video is found.'),
    (Icons.download_for_offline_rounded, 'Tap to download', 'Pick the video, tap Download, and watch it offline in your Library.'),
    (Icons.gavel_rounded, 'Disclaimer',
        'Only download videos you own or have permission to save.\n\nGet permission from the owner before you repost videos or photos. '
            'Downloading or re-uploading content without permission, or any violation of intellectual property rights, is the sole '
            'responsibility of the user. Video Downloader 360 is not affiliated with any of the listed sites.'),
  ];

  void _finish() => app.set('onboarded', true);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: _finish, child: const Text('Skip')),
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                for (final (icon, title, text) in _pages)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    // Scrolls when the text doesn't fit (small phone or large font).
                    child: Center(child: SingleChildScrollView(child: Column(children: [
                      Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(colors: [brand, accent], begin: Alignment.topLeft, end: Alignment.bottomRight),
                          boxShadow: [BoxShadow(color: brand.withValues(alpha: .3), blurRadius: 30, offset: const Offset(0, 12))],
                        ),
                        child: Icon(icon, size: 70, color: Colors.white),
                      ),
                      const SizedBox(height: 40),
                      Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                      const SizedBox(height: 16),
                      Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5)),
                    ]))),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _pages.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                width: i == _page ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(color: i == _page ? cs.primary : cs.outlineVariant, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: FilledButton(
              onPressed: last ? _finish : () => _pc.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
              child: Text(last ? 'I understand, let\'s go' : 'Next'),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- main shell

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  final _browser = GlobalKey<BrowserScreenState>();

  @override
  void initState() {
    super.initState();
    if (!app.askedNotif) WidgetsBinding.instance.addPostFrameCallback((_) => _askNotifications());
  }

  Future<void> _askNotifications() async {
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.notifications_active_rounded, size: 40),
        title: const Text('Stay in the loop'),
        content: const Text('Allow notifications to see download progress and know when your video is ready.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Allow')),
        ],
      ),
    );
    allow == true ? await app.requestNotifications() : app.set('askedNotif', true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_tab != 0) return setState(() => _tab = 0);
        if (await _browser.currentState?.goBack() ?? false) return;
        SystemNavigator.pop();
      },
      child: Scaffold(
        body: IndexedStack(index: _tab, children: [
          BrowserScreen(key: _browser),
          const DownloadsScreen(),
          const LibraryScreen(),
        ]),
        bottomNavigationBar: ListenableBuilder(
          listenable: app,
          builder: (_, _) {
            final running = app.downloads.where((d) => d.status == DlStatus.running).length;
            return NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                const NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Browse'),
                NavigationDestination(
                    icon: Badge(isLabelVisible: running > 0, label: Text('$running'), child: const Icon(Icons.downloading_outlined)),
                    selectedIcon: const Icon(Icons.downloading_rounded),
                    label: 'Downloads'),
                const NavigationDestination(
                    icon: Icon(Icons.video_library_outlined), selectedIcon: Icon(Icons.video_library_rounded), label: 'Library'),
              ],
            );
          },
        ),
      ),
    );
  }
}
