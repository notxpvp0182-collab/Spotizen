import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/models/settings_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';

class SettingsPage extends StatefulWidget {
  final AppState appState;
  const SettingsPage({super.key, required this.appState});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late TextEditingController _backendCtrl;
  late TextEditingController _uriCtrl;
  late TextEditingController _hostCtrl;
  late TextEditingController _portCtrl;
  final TextEditingController _passwordCtrl = TextEditingController();
  late LavalinkConfigMode _mode;
  late bool _secure;

  @override
  void initState() {
    super.initState();
    _syncFromConfig(widget.appState.lavalinkConfig);
    widget.appState.refreshCacheSize();
  }

  void _syncFromConfig(LavalinkConfig cfg) {
    _backendCtrl = TextEditingController(text: cfg.backendUrl);
    _uriCtrl = TextEditingController(text: cfg.customUri);
    _hostCtrl = TextEditingController(text: cfg.customHost);
    _portCtrl = TextEditingController(text: cfg.customPort.toString());
    _mode = cfg.mode;
    _secure = cfg.customSecure;
  }

  @override
  void dispose() {
    _backendCtrl.dispose();
    _uriCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  LavalinkConfig _draftConfig() {
    return widget.appState.lavalinkConfig.copyWith(
      backendUrl: _backendCtrl.text.trim().isEmpty
          ? AppConstants.defaultBackendUrl
          : _backendCtrl.text.trim(),
      mode: _mode,
      customUri: _uriCtrl.text.trim(),
      customHost: _hostCtrl.text.trim(),
      customPort: int.tryParse(_portCtrl.text.trim()) ?? AppConstants.defaultLavalinkPort,
      customSecure: _secure,
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final settings = appState.settings;
    final colors = SpitizenColors.fromSettings(settings);
    final health = appState.lavalinkHealth;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [
        const Text(
          'Settings',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),

        // 1. APPEARANCE
        _SettingsSection(
          title: 'Appearance',
          icon: Icons.palette_outlined,
          colors: colors,
          children: [
            SwitchListTile(
              title: const Text('Dark Mode'),
              subtitle: const Text('Deep obsidian surface vs graphite charcoal'),
              value: settings.darkMode,
              onChanged: (v) => appState.updateSettings(settings.copyWith(darkMode: v)),
            ),
            SwitchListTile(
              title: const Text('AMOLED Mode'),
              subtitle: const Text('Pure black (#000000) background for OLED battery savings'),
              value: settings.amoledMode,
              onChanged: (v) => appState.updateSettings(settings.copyWith(amoledMode: v)),
            ),
            ListTile(
              title: const Text('Red Accent'),
              subtitle: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: RedAccentOption.values.map((opt) {
                  return ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: opt.color, radius: 7),
                    label: Text(opt.label),
                    selected: settings.redAccent == opt,
                    onSelected: (_) => appState.updateSettings(settings.copyWith(redAccent: opt)),
                  );
                }).toList(),
              ),
            ),
            ListTile(
              title: const Text('Animation Level'),
              trailing: DropdownButton<AnimationLevel>(
                value: settings.animationLevel,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: AnimationLevel.full, child: Text('Full')),
                  DropdownMenuItem(value: AnimationLevel.subtle, child: Text('Subtle')),
                  DropdownMenuItem(value: AnimationLevel.off, child: Text('Off')),
                ],
                onChanged: (v) {
                  if (v != null) appState.updateSettings(settings.copyWith(animationLevel: v));
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Compact Mode'),
              subtitle: const Text('Tighter rows & cards to show more tracks at once'),
              value: settings.compactMode,
              onChanged: (v) => appState.updateSettings(settings.copyWith(compactMode: v)),
            ),
          ],
        ),

        // 2. PLAYBACK
        _SettingsSection(
          title: 'Playback',
          icon: Icons.play_circle_outline_rounded,
          colors: colors,
          children: [
            SwitchListTile(
              title: const Text('Autoplay'),
              subtitle: const Text('Continue with related tracks when queue finishes'),
              value: settings.autoplay,
              onChanged: (v) => appState.updateSettings(settings.copyWith(autoplay: v)),
            ),
            SwitchListTile(
              title: const Text('Default Shuffle'),
              value: settings.defaultShuffle,
              onChanged: (v) => appState.updateSettings(settings.copyWith(defaultShuffle: v)),
            ),
            ListTile(
              title: const Text('Default Repeat'),
              trailing: DropdownButton<SpitizenRepeatMode>(
                value: settings.defaultRepeat,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: SpitizenRepeatMode.off, child: Text('Off')),
                  DropdownMenuItem(value: SpitizenRepeatMode.all, child: Text('All')),
                  DropdownMenuItem(value: SpitizenRepeatMode.one, child: Text('One')),
                ],
                onChanged: (v) {
                  if (v != null) appState.updateSettings(settings.copyWith(defaultRepeat: v));
                },
              ),
            ),
            ListTile(
              title: Text('Crossfade (${settings.crossfadeSeconds}s)'),
              subtitle: Slider(
                value: settings.crossfadeSeconds.toDouble(),
                min: 0,
                max: 12,
                divisions: 12,
                label: '${settings.crossfadeSeconds}s',
                onChanged: (v) =>
                    appState.updateSettings(settings.copyWith(crossfadeSeconds: v.round())),
              ),
            ),
          ],
        ),

        // 3. AUDIO & DATA SAVER
        _SettingsSection(
          title: 'Audio & Data Saver',
          icon: Icons.graphic_eq_rounded,
          colors: colors,
          children: [
            ListTile(
              title: const Text('Audio Quality'),
              subtitle: const Text('Uses genuine upstream stream quality without re-encoding'),
              trailing: DropdownButton<AudioQualityMode>(
                value: settings.audioQuality,
                underline: const SizedBox.shrink(),
                items: AudioQualityMode.values
                    .map((q) => DropdownMenuItem(value: q, child: Text(q.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) appState.updateSettings(settings.copyWith(audioQuality: v));
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Data Saver'),
              subtitle: const Text('Lower artwork resolution, tighter API batches & slower debounce'),
              value: settings.dataSaverEnabled,
              onChanged: (v) => appState.updateSettings(settings.copyWith(dataSaverEnabled: v)),
            ),
            SwitchListTile(
              title: const Text('Wi-Fi Preferred'),
              subtitle: const Text('Prefer cached metadata and compact requests on cellular'),
              value: settings.wifiPreferred,
              onChanged: (v) => appState.updateSettings(settings.copyWith(wifiPreferred: v)),
            ),
            SwitchListTile(
              title: const Text('Mobile Data Warning'),
              subtitle: const Text('Prompt before streaming audio over mobile cellular networks'),
              value: settings.mobileDataWarning,
              onChanged: (v) => appState.updateSettings(settings.copyWith(mobileDataWarning: v)),
            ),
          ],
        ),

        // 4. LAVALINK
        _SettingsSection(
          title: 'Lavalink',
          icon: Icons.dns_outlined,
          colors: colors,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LavalinkStatusCard(health: health, colors: colors),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _backendCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Spitizen Backend URL',
                      hintText: 'https://your-spitizen-backend.example.com',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Backend Default (Node 1)'),
                        selected: _mode == LavalinkConfigMode.backendDefault,
                        onSelected: (_) => setState(() => _mode = LavalinkConfigMode.backendDefault),
                      ),
                      ChoiceChip(
                        label: const Text('URI Mode'),
                        selected: _mode == LavalinkConfigMode.customUri,
                        onSelected: (_) => setState(() => _mode = LavalinkConfigMode.customUri),
                      ),
                      ChoiceChip(
                        label: const Text('Host Mode'),
                        selected: _mode == LavalinkConfigMode.customHost,
                        onSelected: (_) => setState(() => _mode = LavalinkConfigMode.customHost),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_mode == LavalinkConfigMode.backendDefault)
                    Text(
                      'Default Node: ${AppConstants.defaultLavalinkIdentifier} '
                      '(${AppConstants.defaultLavalinkHost}:${AppConstants.defaultLavalinkPort} • '
                      '${AppConstants.defaultLavalinkLocation} / ${AppConstants.defaultLavalinkProvider}). '
                      'Production password stays strictly on your backend server.',
                      style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
                    ),
                  if (_mode == LavalinkConfigMode.customUri) ...[
                    TextField(
                      controller: _uriCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Lavalink URI',
                        hintText: 'http://ms1.nexiohost.in:8024',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_mode == LavalinkConfigMode.customHost) ...[
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _hostCtrl,
                            decoration: const InputDecoration(labelText: 'Host'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _portCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Port'),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use HTTPS / TLS'),
                      value: _secure,
                      onChanged: (v) => setState(() => _secure = v),
                    ),
                  ],
                  if (_mode != LavalinkConfigMode.backendDefault) ...[
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'Lavalink Password',
                        hintText: appState.lavalinkConfig.hasSavedPassword
                            ? 'Saved securely (enter new value to replace)'
                            : 'Enter custom Lavalink password',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Stored only in OS-encrypted storage. Never shown in plain text or logs.',
                      style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () async {
                          final res = await appState.testLavalinkConnection(
                            overrideConfig: _draftConfig(),
                            passwordOverride: _passwordCtrl.text.trim(),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('${res.statusLabel}: ${res.message}')),
                            );
                          }
                        },
                        icon: const Icon(Icons.network_check_rounded, size: 18),
                        label: const Text('Test Connection'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final pwd = _passwordCtrl.text.trim();
                          await appState.saveLavalinkConfig(
                            _draftConfig(),
                            newPassword: pwd.isEmpty ? null : pwd,
                          );
                          _passwordCtrl.clear();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Lavalink settings saved securely')),
                            );
                          }
                        },
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Save'),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await appState.resetLavalinkConfig();
                          setState(() {
                            _backendCtrl.text = AppConstants.defaultBackendUrl;
                            _uriCtrl.clear();
                            _hostCtrl.text = AppConstants.defaultLavalinkHost;
                            _portCtrl.text = AppConstants.defaultLavalinkPort.toString();
                            _passwordCtrl.clear();
                            _mode = LavalinkConfigMode.backendDefault;
                            _secure = false;
                          });
                        },
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Reset'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        // 5. STORAGE
        _SettingsSection(
          title: 'Storage & Cache',
          icon: Icons.storage_rounded,
          colors: colors,
          children: [
            ListTile(
              title: const Text('Cache Size Limit'),
              subtitle: Text('Currently using ${_formatBytes(appState.cacheBytes)} (Artwork, Metadata & Search)'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final mb in [100, 250, 500, 1024])
                    ChoiceChip(
                      label: Text(mb == 1024 ? '1 GB' : '$mb MB'),
                      selected: settings.cacheLimitMb == mb,
                      onSelected: (_) => appState.updateSettings(settings.copyWith(cacheLimitMb: mb)),
                    ),
                  ActionChip(
                    label: Text(
                      [100, 250, 500, 1024].contains(settings.cacheLimitMb)
                          ? 'Custom'
                          : 'Custom (${settings.cacheLimitMb} MB)',
                    ),
                    onPressed: () => _pickCustomCacheLimit(context, settings),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                onPressed: () async {
                  await appState.clearCache();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Cache cleared (credentials & library untouched)'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Clear Cache'),
              ),
            ),
          ],
        ),

        // 6. NOTIFICATIONS
        _SettingsSection(
          title: 'Notifications',
          icon: Icons.notifications_none_rounded,
          colors: colors,
          children: [
            SwitchListTile(
              title: const Text('Playback Notification'),
              subtitle: const Text('Show active playback status in Android notification shade'),
              value: settings.playbackNotification,
              onChanged: (v) =>
                  appState.updateSettings(settings.copyWith(playbackNotification: v)),
            ),
            SwitchListTile(
              title: const Text('Media Controls'),
              subtitle: const Text('Enable Previous / Play-Pause / Next & Bluetooth controls'),
              value: settings.mediaControls,
              onChanged: (v) => appState.updateSettings(settings.copyWith(mediaControls: v)),
            ),
          ],
        ),

        // 7. PERFORMANCE
        _SettingsSection(
          title: 'Performance',
          icon: Icons.speed_rounded,
          colors: colors,
          children: [
            SwitchListTile(
              title: const Text('Low Memory Mode'),
              subtitle: const Text('Caps RAM image cache to 25 MB for low-end Android phones'),
              value: settings.lowMemoryMode,
              onChanged: (v) => appState.updateSettings(settings.copyWith(lowMemoryMode: v)),
            ),
            SwitchListTile(
              title: const Text('Reduced Animations'),
              subtitle: const Text('Disables transitions & ambient effects to reduce CPU/GPU work'),
              value: settings.reducedAnimations,
              onChanged: (v) => appState.updateSettings(settings.copyWith(reducedAnimations: v)),
            ),
            ListTile(
              title: const Text('Image Quality'),
              trailing: DropdownButton<ImageQualityMode>(
                value: settings.imageQuality,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: ImageQualityMode.auto, child: Text('Auto')),
                  DropdownMenuItem(value: ImageQualityMode.high, child: Text('High')),
                  DropdownMenuItem(value: ImageQualityMode.medium, child: Text('Medium')),
                  DropdownMenuItem(value: ImageQualityMode.low, child: Text('Low')),
                ],
                onChanged: (v) {
                  if (v != null) appState.updateSettings(settings.copyWith(imageQuality: v));
                },
              ),
            ),
          ],
        ),

        // 8. ABOUT
        _SettingsSection(
          title: 'About',
          icon: Icons.info_outline_rounded,
          colors: colors,
          children: [
            const ListTile(
              title: Text('Application'),
              trailing: Text(AppConstants.appName),
            ),
            const ListTile(
              title: Text('Version'),
              trailing: Text(AppConstants.version),
            ),
            const ListTile(
              title: Text('Build Number'),
              trailing: Text(AppConstants.buildNumber),
            ),
            ListTile(
              title: const Text('Open Source Licenses'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showLicensePage(
                context: context,
                applicationName: AppConstants.appName,
                applicationVersion: '${AppConstants.version}+${AppConstants.buildNumber}',
              ),
            ),
            ListTile(
              title: const Text('Credits'),
              subtitle: const Text('Spitizen — Red & Black Music Player powered by Lavalink v4'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Spitizen Credits'),
                  content: const Text(
                    'Built with Flutter, just_audio, audio_service, and Node.js Lavalink v4 bridge.\n\n'
                    'Default Lavalink Node: Node 1 (US / AIMBOT).',
                  ),
                  actions: [
                    FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickCustomCacheLimit(BuildContext context, AppSettings settings) async {
    final ctrl = TextEditingController(text: settings.cacheLimitMb.toString());
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom Cache Size (MB)'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(hintText: '50 - 4096 MB'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(ctrl.text.trim());
              if (parsed != null) Navigator.pop(ctx, parsed.clamp(50, 4096));
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (value != null) {
      await widget.appState.updateSettings(settings.copyWith(cacheLimitMb: value));
    }
  }
}

class _SettingsSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final SpitizenColors colors;
  final List<Widget> children;

  const _SettingsSection({
    required this.title,
    required this.icon,
    required this.colors,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border, width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Icon(icon, size: 19, color: colors.accent),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: colors.accent,
                  ),
                ),
              ],
            ),
          ),
          ...children,
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _LavalinkStatusCard extends StatelessWidget {
  final LavalinkHealthResult health;
  final SpitizenColors colors;

  const _LavalinkStatusCard({required this.health, required this.colors});

  @override
  Widget build(BuildContext context) {
    final Color statusColor;
    switch (health.status) {
      case LavalinkConnectionStatus.connected:
        statusColor = const Color(0xFF22C55E);
      case LavalinkConnectionStatus.connecting:
        statusColor = const Color(0xFFF59E0B);
      case LavalinkConnectionStatus.failed:
        statusColor = const Color(0xFFEF4444);
      case LavalinkConnectionStatus.disconnected:
        statusColor = colors.textMuted;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.elevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  health.statusLabel +
                      (health.version != null ? ' • v${health.version}' : ''),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                Text(
                  health.message,
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          if (health.latencyMs != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${health.latencyMs} ms',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: statusColor),
              ),
            ),
        ],
      ),
    );
  }
}
