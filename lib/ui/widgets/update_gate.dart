import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/app_state.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/spotizen_theme.dart';

/// Wraps the app. When a newer release exists it shows an "Update available" card.
/// A release whose notes contain [mandatory] blocks the app until the user updates.
class UpdateGate extends StatefulWidget {
  final AppState appState;
  final Widget child;
  const UpdateGate({super.key, required this.appState, required this.child});

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  late final UpdateService _service = UpdateService(storage: widget.appState.storage);
  UpdateInfo? _info;
  bool _dismissed = false;
  bool _busy = false;
  double _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    // Small delay so the update check never slows down the first screen.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final info = await _service.checkForUpdate();
    if (!mounted || info == null) return;
    setState(() => _info = info);
  }

  Future<void> _update() async {
    final info = _info;
    if (info == null || _busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    final err = await _service.startUpdate(info, (p) {
      if (mounted) setState(() => _progress = p);
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final show = info != null && (info.mandatory || !_dismissed);
    return Stack(
      children: [
        widget.child,
        if (show) _buildOverlay(info!),
      ],
    );
  }

  Widget _buildOverlay(UpdateInfo info) {
    final colors = SpotizenColors.fromSettings(widget.appState.settings);
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.72),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: colors.elevated,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.system_update_rounded, color: colors.accent, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          info.mandatory ? 'Update required' : 'Update available',
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Spotizen ${info.version}${info.sizeLabel.isEmpty ? '' : '  •  ${info.sizeLabel}'}'
                    '\nYou have ${AppConstants.version}',
                    style: TextStyle(color: colors.textSecondary, fontSize: 13.5, height: 1.4),
                  ),
                  if (info.notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 130),
                      child: SingleChildScrollView(
                        child: Text(
                          info.notes,
                          style: TextStyle(color: colors.textPrimary, fontSize: 13, height: 1.4),
                        ),
                      ),
                    ),
                  ],
                  if (info.mandatory) ...[
                    const SizedBox(height: 12),
                    Text(
                      'This update is required to keep using the app.',
                      style: TextStyle(color: colors.accent, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: _progress > 0 ? _progress : null,
                      color: colors.accent,
                      backgroundColor: colors.card,
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _progress > 0 ? 'Downloading ${(_progress * 100).round()}%' : 'Starting download…',
                      style: TextStyle(color: colors.textSecondary, fontSize: 12),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: TextStyle(color: colors.accent, fontSize: 12.5)),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!info.mandatory && !_busy)
                        TextButton(
                          onPressed: () => setState(() => _dismissed = true),
                          child: const Text('Later'),
                        ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy ? null : _update,
                        style: FilledButton.styleFrom(backgroundColor: colors.accent),
                        child: Text(_busy ? 'Updating…' : 'Update now'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
