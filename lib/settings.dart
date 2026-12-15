import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'core.dart';
import 'vpn.dart';

void shareApp() => SharePlus.instance.share(ShareParams(
    text: 'I save videos from Instagram, TikTok, Facebook, X and more with VidGrab. Give it a try!', subject: 'VidGrab'));

void sendFeedback() => launchUrl(Uri(scheme: 'mailto', queryParameters: {'subject': 'VidGrab $appVersion feedback'}));

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _section(BuildContext context, String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Text(title, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800)),
          ),
          Card(clipBehavior: Clip.antiAlias, child: Column(children: children)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w800))),
        body: ListenableBuilder(
          listenable: Listenable.merge([app, vpn]),
          builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: FilledButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HowToScreen())),
                icon: const Icon(Icons.lightbulb_outline_rounded),
                label: const Text('How to download'),
              ),
            ),
            _section(context, 'Downloads', [
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: const Text('Saved to'),
                subtitle: Text(app.downloadDir.path),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.wifi_rounded),
                title: const Text('Download on Wi-Fi only'),
                subtitle: const Text('Save your mobile data'),
                value: app.wifiOnly,
                onChanged: (v) => app.set('wifiOnly', v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.photo_library_outlined),
                title: const Text('Also save to gallery'),
                subtitle: const Text('Copy finished videos to Photos / Gallery'),
                value: app.saveToGallery,
                onChanged: (v) => app.set('saveToGallery', v),
              ),
            ]),
            _section(context, 'Browser', [
              ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: const Text('VPN (WireGuard)'),
                subtitle: Text(vpn.on ? 'Connected' : app.vpnConfig.isEmpty ? 'Not set up' : 'Off'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VpnScreen())),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.block_rounded),
                title: const Text('Block ads & pop-ups'),
                subtitle: const Text('Stops redirects to known ad sites'),
                value: app.blockAds,
                onChanged: (v) => app.set('blockAds', v),
              ),
              ListTile(
                leading: const Icon(Icons.search_rounded),
                title: const Text('Search engine'),
                subtitle: Text(app.engine),
                onTap: () => showDialog(
                  context: context,
                  builder: (c) => SimpleDialog(
                    title: const Text('Search engine'),
                    children: [
                      RadioGroup<String>(
                        groupValue: app.engine,
                        onChanged: (v) {
                          app.set('engine', v!);
                          Navigator.pop(c);
                        },
                        child: Column(children: [
                          for (final e in searchEngines.keys) RadioListTile<String>(value: e, title: Text(e)),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.cleaning_services_outlined),
                title: const Text('Clear cache'),
                onTap: () async {
                  final w = WebViewController();
                  await w.clearCache();
                  await w.clearLocalStorage();
                  if (context.mounted) _snack(context, 'Cache cleared');
                },
              ),
              ListTile(
                leading: const Icon(Icons.history_toggle_off_rounded),
                title: const Text('Clear browsing history'),
                onTap: () {
                  app.clearHistory();
                  _snack(context, 'History cleared');
                },
              ),
              ListTile(
                leading: const Icon(Icons.cookie_outlined),
                title: const Text('Clear cookies'),
                subtitle: const Text('Signs you out of sites'),
                onTap: () async {
                  await WebViewCookieManager().clearCookies();
                  if (context.mounted) _snack(context, 'Cookies cleared');
                },
              ),
            ]),
            _section(context, 'Help', [
              ListTile(leading: const Icon(Icons.feedback_outlined), title: const Text('Send feedback'), onTap: sendFeedback),
              ListTile(
                leading: const Icon(Icons.gavel_rounded),
                title: const Text('Disclaimer'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InfoScreen('Disclaimer', disclaimerText))),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InfoScreen('Privacy policy', privacyText))),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Terms of use'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InfoScreen('Terms of use', termsText))),
              ),
              ListTile(leading: const Icon(Icons.share_outlined), title: const Text('Share with friends'), onTap: shareApp),
            ]),
            Center(child: Text('VidGrab $appVersion', style: Theme.of(context).textTheme.bodySmall)),
          ]),
        ),
      );
}

/// History (history: true) or bookmarks. Pops with the URL the user picked.
class VisitsScreen extends StatelessWidget {
  const VisitsScreen({super.key, required this.history});
  final bool history;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final list = history ? app.history : app.bookmarks;
          return Scaffold(
            appBar: AppBar(
              title: Text(history ? 'History' : 'Bookmarks', style: const TextStyle(fontWeight: FontWeight.w800)),
              actions: [
                if (history && list.isNotEmpty) TextButton(onPressed: app.clearHistory, child: const Text('Clear all')),
              ],
            ),
            body: list.isEmpty
                ? Center(child: Text(history ? 'No history yet' : 'No bookmarks yet.\nUse the ⋮ menu on any page to add one.', textAlign: TextAlign.center))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final v = list[i];
                      return ListTile(
                        leading: Icon(history ? Icons.public_rounded : Icons.bookmark_rounded),
                        title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(v.url, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.pop(context, v.url),
                        trailing: IconButton(tooltip: 'Remove', icon: const Icon(Icons.close_rounded), onPressed: () => app.removeVisit(list, v)),
                      );
                    },
                  ),
          );
        },
      );
}

class HowToScreen extends StatelessWidget {
  const HowToScreen({super.key});

  static const _steps = [
    (Icons.content_paste_rounded, 'Paste a link', 'Copy the video link in YouTube, Instagram, TikTok or any app (Share → Copy link). In VidGrab tap the Paste button. YouTube asks video or audio; other sites start downloading by themselves.'),
    (Icons.play_circle_outline_rounded, 'Or browse and play', 'Tap a site on the Browse tab, sign in if needed, open the post and start the video.'),
    (Icons.download_rounded, 'Tap Download', 'The button at the bottom turns red and shows how many videos were found. Tap it, then tap Get.'),
    (Icons.video_library_rounded, 'Watch offline', 'Follow progress in Downloads. Finished videos are in your Library and, if turned on, your gallery.'),
    (Icons.tips_and_updates_outlined, 'Tips', 'Nothing found? Try "Desktop site" in the ⋮ menu, or reload the page and play the video again. '
        'Some sites stream videos in pieces or protect them; those can\'t be saved.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('How to download', style: TextStyle(fontWeight: FontWeight.w800))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final (i, (icon, title, text)) in _steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  leading: CircleAvatar(radius: 24, child: Icon(icon)),
                  title: Text(i < 4 ? '${i + 1}. $title' : title, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(text)),
                ),
              ),
            ),
        ]),
      );
}

class InfoScreen extends StatelessWidget {
  const InfoScreen(this.title, this.text, {super.key});
  final String title, text;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
        body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Text(text, style: const TextStyle(fontSize: 16, height: 1.5))),
      );
}

const disclaimerText = '''Only download videos you own or have permission to save.

Get permission from the owner before you repost videos or photos. Downloading or re-uploading content without permission, and any violation of intellectual property rights, is the sole responsibility of the user.

Downloading from YouTube may break YouTube's Terms of Service; only save videos you have the right to save.

VidGrab is not affiliated with, endorsed by, or connected to YouTube, Instagram, Facebook, TikTok, X, or any other site listed in the app. All trademarks belong to their owners.''';

const privacyText = '''VidGrab works entirely on your device.

• We do not run servers and do not collect, store or sell any personal data.
• Your browsing history, bookmarks and settings are stored only on your device. You can clear them in Settings.
• Sites you visit inside VidGrab may set their own cookies, under their own privacy policies. You can clear cookies in Settings.
• Downloaded videos are saved on your device and, if you allow it, in your gallery.
• Notification permission is used only to show download progress.''';

const termsText = '''By using VidGrab you agree that:

1. You will only download content that you own, that is licensed for download, or that you have the owner's permission to save.
2. You will follow the terms of service of every site you visit through VidGrab.
3. You are solely responsible for how you use downloaded content.
4. VidGrab is provided "as is", without warranty of any kind. Some videos cannot be downloaded because of how a site delivers or protects them.''';
