import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wireguard_flutter/wireguard_flutter.dart';

import 'core.dart';

/// Returns the Endpoint host of a WireGuard config, or null if the config is not usable.
String? wgEndpointHost(String conf) {
  if (!conf.contains('[Interface]') || !conf.contains('[Peer]')) return null;
  if (!RegExp(r'^\s*PrivateKey\s*=\s*\S+', multiLine: true).hasMatch(conf)) return null;
  final m = RegExp(r'^\s*Endpoint\s*=\s*(\S+)', multiLine: true).firstMatch(conf);
  if (m == null) return null;
  final ep = m.group(1)!;
  // "[2001:db8::1]:51820" or "host:51820"
  final m6 = RegExp(r'^\[([0-9a-fA-F:.]+)\]:\d+$').firstMatch(ep);
  if (m6 != null) return m6.group(1);
  final m4 = RegExp(r'^([^\[\]:]+):\d+$').firstMatch(ep);
  return m4?.group(1);
}

class Vpn extends ChangeNotifier {
  final _wg = WireGuardFlutter.instance;
  VpnStage stage = VpnStage.disconnected;
  Future<void>? _ready;
  String? error;

  bool get supported => defaultTargetPlatform == TargetPlatform.android;
  bool get on => stage == VpnStage.connected;
  bool get busy => stage == VpnStage.connecting || stage == VpnStage.preparing || stage == VpnStage.disconnecting;

  // initialize() shows Android's VPN consent dialog, so it runs once a config exists,
  // before the first tap: otherwise connecting asks for consent a second time.
  Future<void> prepare() => _ready ??= () async {
        _wg.vpnStageSnapshot.listen((s) {
          stage = s;
          notifyListeners();
        });
        await _wg.initialize(interfaceName: 'vidgrab');
      }()
          .catchError((Object e) {
        _ready = null;
        throw e;
      });

  Future<void> toggle() async {
    error = null;
    try {
      await prepare();
      if (on || busy) {
        await _wg.stopVpn();
        return;
      }
      final conf = app.vpnConfig;
      final host = wgEndpointHost(conf);
      if (host == null) {
        error = 'Import a valid WireGuard config first.';
      } else {
        await _wg.startVpn(serverAddress: host, wgQuickConfig: conf, providerBundleIdentifier: 'com.vidgrab.app.WGExtension');
      }
    } catch (e) {
      error = '$e'.contains('Permission')
          ? 'Tap OK on Android\'s VPN request, then turn the switch on again.'
          : 'Could not connect: $e';
      stage = VpnStage.disconnected;
    }
    notifyListeners();
  }
}

final vpn = Vpn();

class VpnScreen extends StatelessWidget {
  const VpnScreen({super.key});

  /// Opens the VPN screen, asking Android for VPN permission first if a config is saved.
  static void open(BuildContext context) {
    if (vpn.supported && app.vpnConfig.isNotEmpty) vpn.prepare().ignore();
    Navigator.push(context, MaterialPageRoute(builder: (_) => const VpnScreen()));
  }

  static const _signupUrl = 'https://account.protonvpn.com/signup';
  static const _configUrl = 'https://account.protonvpn.com/downloads#wireguard-configuration';
  static const _steps = [
    'Create a free Proton VPN account (button below) and sign in.',
    'Open the WireGuard config page (button below). Scroll to "WireGuard configuration".',
    'Enter any device name, choose platform "Android", and pick a free server (marked FREE).',
    'Tap "Create" and then "Download". A .conf file is saved to your phone.',
    'Come back here, tap "Import config file", choose that .conf file, then turn the switch on.',
  ];

  Future<void> _import(BuildContext context) async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    final text = await files.first.xFile.readAsString().catchError((_) => '');
    if (!context.mounted) return;
    _save(context, text);
  }

  Future<void> _paste(BuildContext context) async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Paste WireGuard config'),
        content: TextField(
          controller: c,
          maxLines: 10,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(hintText: '[Interface]\nPrivateKey = …\n\n[Peer]\nEndpoint = …', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (text != null && context.mounted) _save(context, text);
  }

  void _save(BuildContext context, String text) {
    final host = wgEndpointHost(text);
    if (host == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('That is not a WireGuard config. It needs [Interface] with PrivateKey and [Peer] with Endpoint.')));
      return;
    }
    app.set('vpnConfig', text.trim());
    if (vpn.supported) vpn.prepare().ignore();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('VPN', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListenableBuilder(
        listenable: Listenable.merge([app, vpn]),
        builder: (context, _) {
          final host = wgEndpointHost(app.vpnConfig);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Icon(vpn.on ? Icons.shield_rounded : Icons.shield_outlined, size: 80, color: vpn.on ? Colors.green : cs.outline),
                  const SizedBox(height: 12),
                  Text(
                    vpn.on ? 'Protected' : vpn.busy ? 'Connecting…' : 'Not connected',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  if (host != null) Text('Server: $host', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 16),
                  if (!vpn.supported)
                    const Text('The VPN switch works on Android. On iPhone it needs an extra Apple setup step (see README).',
                        textAlign: TextAlign.center)
                  else
                    Transform.scale(
                      scale: 1.4,
                      child: Switch(
                        value: vpn.on || vpn.busy,
                        onChanged: host == null ? null : (_) => vpn.toggle(),
                      ),
                    ),
                  if (vpn.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(vpn.error!, textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.file_open_outlined),
                  title: Text(host == null ? 'Import config file' : 'Replace config file'),
                  subtitle: const Text('A WireGuard .conf file'),
                  onTap: () => _import(context),
                ),
                ListTile(leading: const Icon(Icons.content_paste_rounded), title: const Text('Paste config text'), onTap: () => _paste(context)),
                if (host != null)
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded),
                    title: const Text('Remove config'),
                    enabled: !vpn.on && !vpn.busy,
                    onTap: () => app.set('vpnConfig', ''),
                  ),
              ]),
            ),
            const SizedBox(height: 24),
            Text('How to get a free config', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final (i, step) in _steps.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 13))),
                title: Text(step),
              ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: () => launchUrl(Uri.parse(_signupUrl), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.person_add_alt_rounded),
              label: const Text('1. Create a free Proton account'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => launchUrl(Uri.parse(_configUrl), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('2. Open the WireGuard config page'),
            ),
            const SizedBox(height: 16),
            Text('Your config contains a private key. It stays on this device only. Free servers can be busy at peak times.',
                style: Theme.of(context).textTheme.bodySmall),
          ]);
        },
      ),
    );
  }
}
