import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/models/settings_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/spitizen_artwork.dart';

class SettingsPage extends StatefulWidget {
  final AppState appState;
  const SettingsPage({super.key, required this.appState});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int? _selectedCategoryIndex;
  final TextEditingController _nodeNameCtrl = TextEditingController();
  late TextEditingController _uriCtrl;
  late TextEditingController _hostCtrl;
  late TextEditingController _portCtrl;
  final TextEditingController _passwordCtrl = TextEditingController();
  late TextEditingController _discordIdCtrl;
  late LavalinkConfigMode _mode;
  late bool _secure;

  static const _categories = <({String title, IconData icon})>[
    (title: 'Appearance', icon: Icons.palette_rounded),
    (title: 'Playback', icon: Icons.play_circle_fill_rounded),
    (title: 'Audio & Data', icon: Icons.graphic_eq_rounded),
    (title: 'Lavalink', icon: Icons.router_rounded),
    (title: 'Storage & Cache', icon: Icons.sd_storage_rounded),
    (title: 'Performance', icon: Icons.bolt_rounded),
    (title: 'About Spotizen', icon: Icons.info_rounded),
  ];

  @override
  void initState() {
    super.initState();
    final cfg = widget.appState.lavalinkConfig;
    _mode = cfg.mode;
    final isCustomHost = cfg.mode == LavalinkConfigMode.customHost &&
        cfg.customHost != AppConstants.defaultLavalinkHost;
    _uriCtrl = TextEditingController(text: cfg.customUri);
    _hostCtrl = TextEditingController(text: isCustomHost ? cfg.customHost : '');
    _portCtrl = TextEditingController(text: isCustomHost ? cfg.customPort.toString() : '');
    _secure = cfg.customSecure;
    _discordIdCtrl = TextEditingController(text: widget.appState.settings.discordClientId);
    widget.appState.refreshCacheSize();
    if (widget.appState.lavalinkHealth.status == LavalinkConnectionStatus.disconnected) {
      widget.appState.testLavalinkConnection();
    }
  }

  @override
  void dispose() {
    _nodeNameCtrl.dispose();
    _uriCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _passwordCtrl.dispose();
    _discordIdCtrl.dispose();
    super.dispose();
  }

  LavalinkConfig _buildDraftConfig() {
    return widget.appState.lavalinkConfig.copyWith(
      mode: _mode,
      customUri: _uriCtrl.text.trim(),
      customHost: _hostCtrl.text.trim().isEmpty
          ? AppConstants.defaultLavalinkHost
          : _hostCtrl.text.trim(),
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
    final colors = SpitizenColors.fromSettings(appState.settings);
    final isDesktop = MediaQuery.sizeOf(context).width >= AppConstants.desktopBreakpoint;

    if (isDesktop) {
      final activeIdx = _selectedCategoryIndex ?? 0;
      return Row(
        children: [
          Container(
            width: 264,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: colors.border, width: 0.7)),
            ),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 4, 8, 16),
                  child: Text(
                    'Settings',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                ),
                ...List.generate(_categories.length, (i) {
                  final cat = _categories[i];
                  final selected = activeIdx == i;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: selected ? colors.accent.withValues(alpha: 0.16) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _selectedCategoryIndex = i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          child: Row(
                            children: [
                              Icon(
                                cat.icon,
                                size: 20,
                                color: selected ? colors.accent : colors.textSecondary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  cat.title,
                                  style: TextStyle(
                                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                    color: selected ? colors.accent : colors.textPrimary,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: selected ? colors.accent : colors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
                      .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey('desktop_cat_$activeIdx'),
                child: _buildCategoryDetail(activeIdx, colors, isDesktop: true),
              ),
            ),
          ),
        ],
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      child: _selectedCategoryIndex == null
          ? _buildMobileCategoryList(colors)
          : _buildCategoryDetail(_selectedCategoryIndex!, colors, isDesktop: false),
    );
  }

  Widget _buildMobileCategoryList(SpitizenColors colors) {
    final health = widget.appState.lavalinkHealth;
    return ListView(
      key: const ValueKey('mobile_category_list'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        ...List.generate(_categories.length, (i) {
          final cat = _categories[i];
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(milliseconds: 180 + (i * 40)),
            curve: Curves.easeOutCubic,
            builder: (_, val, child) => Opacity(
              opacity: val,
              child: Transform.translate(offset: Offset(0, 14 * (1 - val)), child: child),
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: colors.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _selectedCategoryIndex = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.border, width: 0.7),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: colors.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(cat.icon, color: colors.accent, size: 21),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            cat.title,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (i == 3 && health.status == LavalinkConnectionStatus.connected)
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF22C55E),
                              shape: BoxShape.circle,
                            ),
                          ),
                        Icon(Icons.arrow_forward_ios_rounded, size: 15, color: colors.textMuted),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCategoryDetail(int index, SpitizenColors colors, {required bool isDesktop}) {
    final title = _categories[index].title;
    return ListView(
      key: ValueKey('cat_detail_$index'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      children: [
        Row(
          children: [
            if (!isDesktop) ...[
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                onPressed: () => setState(() => _selectedCategoryIndex = null),
              ),
              const SizedBox(width: 4),
            ],
            Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border, width: 0.7),
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: _buildCategoryControls(index, widget.appState.settings, colors),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildCategoryControls(int index, AppSettings settings, SpitizenColors colors) {
    final appState = widget.appState;
    final player = appState.player;

    switch (index) {
      case 0: // Appearance
        return [
          SwitchListTile(
            title: const Text('Dark Theme', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.darkMode,
            onChanged: (v) => appState.updateSettings(settings.copyWith(darkMode: v)),
          ),
          SwitchListTile(
            title: const Text('AMOLED Pure Black', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.amoledMode,
            onChanged: (v) => appState.updateSettings(settings.copyWith(amoledMode: v)),
          ),
          SwitchListTile(
            title: const Text('Compact Layout', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.compactMode,
            onChanged: (v) => appState.updateSettings(settings.copyWith(compactMode: v)),
          ),
          ListTile(
            title: const Text('Red Accent', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: DropdownButton<RedAccentOption>(
              value: settings.redAccent,
              underline: const SizedBox.shrink(),
              items: RedAccentOption.values
                  .map((o) => DropdownMenuItem(value: o, child: Text(o.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) appState.updateSettings(settings.copyWith(redAccent: v));
              },
            ),
          ),
          ListTile(
            title: const Text('Animations', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: DropdownButton<AnimationLevel>(
              value: settings.animationLevel,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: AnimationLevel.full, child: Text('Smooth')),
                DropdownMenuItem(value: AnimationLevel.subtle, child: Text('Balanced')),
                DropdownMenuItem(value: AnimationLevel.off, child: Text('Instant')),
              ],
              onChanged: (v) {
                if (v != null) appState.updateSettings(settings.copyWith(animationLevel: v));
              },
            ),
          ),
        ];

      case 1: // Playback
        return [
          SwitchListTile(
            title: const Text('Discord Rich Presence (Windows)', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.discordRpcEnabled,
            onChanged: (v) => appState.updateSettings(settings.copyWith(discordRpcEnabled: v)),
          ),
          if (settings.discordRpcEnabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _discordIdCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Discord App ID (Spotizen)',
                        hintText: 'Paste Discord Application ID',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      appState.updateSettings(
                        settings.copyWith(discordClientId: _discordIdCtrl.text.trim()),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Discord Rich Presence updated')),
                      );
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
          SwitchListTile(
            title: const Text('Show on Discord', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.discordRpcEnabled,
            onChanged: (v) => appState.updateSettings(settings.copyWith(discordRpcEnabled: v)),
          ),
          SwitchListTile(
            title: const Text('Autoplay', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.autoplay,
            onChanged: (v) => appState.updateSettings(settings.copyWith(autoplay: v)),
          ),
          SwitchListTile(
            title: const Text('Shuffle by Default', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.defaultShuffle,
            onChanged: (v) => appState.updateSettings(settings.copyWith(defaultShuffle: v)),
          ),
          ListTile(
            title: const Text('Repeat Mode', style: TextStyle(fontWeight: FontWeight.w600)),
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
            title: const Text('Playback Speed', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: DropdownButton<double>(
              value: player.playbackSpeed,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 0.75, child: Text('0.75x')),
                DropdownMenuItem(value: 1.0, child: Text('1.0x')),
                DropdownMenuItem(value: 1.25, child: Text('1.25x')),
                DropdownMenuItem(value: 1.5, child: Text('1.5x')),
                DropdownMenuItem(value: 2.0, child: Text('2.0x')),
              ],
              onChanged: (v) {
                if (v != null) player.setPlaybackSpeed(v);
              },
            ),
          ),
          ListTile(
            title: const Text('Sleep Timer', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: DropdownButton<int>(
              value: player.sleepTimerRemaining == null ? 0 : 30,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Off')),
                DropdownMenuItem(value: 15, child: Text('15 min')),
                DropdownMenuItem(value: 30, child: Text('30 min')),
                DropdownMenuItem(value: 60, child: Text('60 min')),
              ],
              onChanged: (v) {
                if (v != null) {
                  player.setSleepTimer(v == 0 ? null : Duration(minutes: v));
                }
              },
            ),
          ),
          ListTile(
            title: Text(
              'Crossfade • ${settings.crossfadeSeconds}s',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Slider(
              value: settings.crossfadeSeconds.toDouble(),
              min: 0,
              max: 12,
              divisions: 12,
              onChanged: (v) =>
                  appState.updateSettings(settings.copyWith(crossfadeSeconds: v.round())),
            ),
          ),
        ];

      case 2: // Audio & Data
        return [
          ListTile(
            title: const Text('Streaming Quality', style: TextStyle(fontWeight: FontWeight.w600)),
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
            title: const Text('Data Saver', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.dataSaverEnabled,
            onChanged: (v) => appState.updateSettings(settings.copyWith(dataSaverEnabled: v)),
          ),
          SwitchListTile(
            title: const Text('Prefer Wi-Fi', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.wifiPreferred,
            onChanged: (v) => appState.updateSettings(settings.copyWith(wifiPreferred: v)),
          ),
          SwitchListTile(
            title: const Text('Mobile Data Alert', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.mobileDataWarning,
            onChanged: (v) => appState.updateSettings(settings.copyWith(mobileDataWarning: v)),
          ),
        ];

      case 3: // Lavalink (Auto / URI Mode / Host Mode — Default URL hidden)
        final health = appState.lavalinkHealth;
        return [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CleanLavalinkBadge(health: health, colors: colors),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Auto'),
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
                const SizedBox(height: 16),
                if (_mode == LavalinkConfigMode.customUri) ...[
                  TextField(
                    controller: _nodeNameCtrl,
                    decoration: const InputDecoration(labelText: 'Node Name'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _uriCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URI',
                      hintText: 'http://host:port',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_mode == LavalinkConfigMode.customHost) ...[
                  TextField(
                    controller: _nodeNameCtrl,
                    decoration: const InputDecoration(labelText: 'Node Name'),
                  ),
                  const SizedBox(height: 10),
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: _passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('SSL / HTTPS'),
                    value: _secure,
                    onChanged: (v) => setState(() => _secure = v),
                  ),
                ],
                Row(
                  children: [
                    FilledButton(
                      onPressed: () async {
                        final pwd = _passwordCtrl.text.trim();
                        final cfg = _buildDraftConfig();
                        await appState.saveLavalinkConfig(
                          cfg,
                          newPassword: pwd.isEmpty ? null : pwd,
                        );
                        _passwordCtrl.clear();
                        await appState.testLavalinkConnection(overrideConfig: cfg);
                      },
                      child: Text(
                        _mode == LavalinkConfigMode.backendDefault ? 'Reconnect' : 'Save & Connect',
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (_mode != LavalinkConfigMode.backendDefault)
                      TextButton(
                        onPressed: () async {
                          await appState.resetLavalinkConfig();
                          setState(() {
                            _nodeNameCtrl.clear();
                            _uriCtrl.clear();
                            _hostCtrl.clear();
                            _portCtrl.clear();
                            _passwordCtrl.clear();
                            _mode = LavalinkConfigMode.backendDefault;
                            _secure = false;
                          });
                          await appState.testLavalinkConnection();
                        },
                        child: const Text('Reset'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ];

      case 4: // Storage & Cache
        return [
          ListTile(
            title: const Text('Used Cache', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: Text(
              _formatBytes(appState.cacheBytes),
              style: TextStyle(color: colors.accent, fontWeight: FontWeight.w700),
            ),
          ),
          ListTile(
            title: const Text('Downloaded Songs', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: Text(
              '${appState.downloads.downloads.length}',
              style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mb in [100, 250, 500, 1024])
                  ChoiceChip(
                    label: Text(mb == 1024 ? '1 GB' : '$mb MB'),
                    selected: settings.cacheLimitMb == mb,
                    onSelected: (_) =>
                        appState.updateSettings(settings.copyWith(cacheLimitMb: mb)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: () async {
                  await appState.clearCache();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Cache cleared')),
                    );
                  }
                },
                icon: const Icon(Icons.cleaning_services_rounded, size: 18),
                label: const Text('Clear Cache'),
              ),
            ),
          ),
        ];

      case 5: // Performance & Notifications
        return [
          SwitchListTile(
            title: const Text('Low Memory Mode', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.lowMemoryMode,
            onChanged: (v) => appState.updateSettings(settings.copyWith(lowMemoryMode: v)),
          ),
          SwitchListTile(
            title: const Text('Reduced Animations', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.reducedAnimations,
            onChanged: (v) => appState.updateSettings(settings.copyWith(reducedAnimations: v)),
          ),
          ListTile(
            title: const Text('Artwork Quality', style: TextStyle(fontWeight: FontWeight.w600)),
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
          SwitchListTile(
            title: const Text('Playback Notification', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.playbackNotification,
            onChanged: (v) =>
                appState.updateSettings(settings.copyWith(playbackNotification: v)),
          ),
          SwitchListTile(
            title: const Text('Lock-Screen & Headset Controls', style: TextStyle(fontWeight: FontWeight.w600)),
            value: settings.mediaControls,
            onChanged: (v) => appState.updateSettings(settings.copyWith(mediaControls: v)),
          ),
        ];

      default: // About Spotizen (কোনো সোর্স লিংক বা লাইসেন্স ছাড়া — শুধু অ্যাপ ইনফো ও Developer: Ahmed)
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
            child: Column(
              children: [
                SpitizenLogo(size: 62, showWordmark: false, accent: colors.accent),
                const SizedBox(height: 12),
                const Text(
                  AppConstants.appName,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  'Spotizen is a fast, modern music streaming and offline audio player crafted for smooth listening across Android and Windows.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textSecondary, fontSize: 13.5, height: 1.45),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          const ListTile(
            title: Text('Developer', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: Text(
              AppConstants.developerName,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          const ListTile(
            title: Text('Version', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: Text(
              AppConstants.version,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const ListTile(
            title: Text('Platform', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: Text('Android & Windows'),
          ),
        ];
    }
  }
}

class _CleanLavalinkBadge extends StatelessWidget {
  final LavalinkHealthResult health;
  final SpitizenColors colors;
  const _CleanLavalinkBadge({required this.health, required this.colors});

  @override
  Widget build(BuildContext context) {
    final connected = health.status == LavalinkConnectionStatus.connected;
    final connecting = health.status == LavalinkConnectionStatus.connecting;
    final color = connected
        ? const Color(0xFF22C55E)
        : (connecting ? const Color(0xFFF59E0B) : colors.accent);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.elevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              connected ? 'Connected' : health.statusLabel,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          if (health.latencyMs != null)
            Text(
              '${health.latencyMs} ms',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: color),
            ),
        ],
      ),
    );
  }
}
