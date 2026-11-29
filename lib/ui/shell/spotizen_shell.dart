import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spotizen_theme.dart';
import '../pages/collection_page.dart';
import '../pages/home_page.dart';
import '../pages/library_page.dart';
import '../pages/search_page.dart';
import '../pages/settings_page.dart';
import 'desktop_bottom_player.dart';
import 'desktop_now_playing_panel.dart';
import 'desktop_sidebar.dart';
import 'mobile_mini_player.dart';

class _PlayPauseIntent extends Intent {
  const _PlayPauseIntent();
}

class _NextTrackIntent extends Intent {
  const _NextTrackIntent();
}

class _PrevTrackIntent extends Intent {
  const _PrevTrackIntent();
}

class _VolumeUpIntent extends Intent {
  const _VolumeUpIntent();
}

class _VolumeDownIntent extends Intent {
  const _VolumeDownIntent();
}

class _MuteIntent extends Intent {
  const _MuteIntent();
}

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

class SpotizenShell extends StatefulWidget {
  final AppState appState;
  const SpotizenShell({super.key, required this.appState});

  @override
  State<SpotizenShell> createState() => _SpotizenShellState();
}

class _SpotizenShellState extends State<SpotizenShell> {
  final FocusNode _searchFocusNode = FocusNode();
  bool _panelOpen = true;
  String? _lastPanelTrackId;

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _isTypingInTextField() {
    final primary = FocusManager.instance.primaryFocus;
    return primary?.context?.widget is EditableText;
  }

  Widget _buildAnimatedMainView(AppState appState) {
    final collection = appState.activeCollection;
    final Widget page;
    final String pageKey;

    if (collection != null) {
      pageKey = 'col_${collection.kind.name}_${collection.id ?? collection.title}';
      page = CollectionPage(appState: appState, route: collection);
    } else {
      pageKey = 'nav_${appState.navIndex}';
      switch (appState.navIndex) {
        case 0:
          page = HomePage(appState: appState);
        case 1:
          page = SearchPage(appState: appState, searchFocusNode: _searchFocusNode);
        case 2:
          page = LibraryPage(appState: appState);
        default:
          page = SettingsPage(appState: appState);
      }
    }

    final dur = appState.settings.reducedAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return AnimatedSwitcher(
      duration: dur,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) {
        if (dur == Duration.zero) return child;
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero).animate(anim),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(pageKey), child: page),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;

    return ListenableBuilder(
      listenable: Listenable.merge([appState, appState.player]),
      builder: (context, _) {
        final colors = SpotizenColors.fromSettings(appState.settings);
        final isDesktop = MediaQuery.sizeOf(context).width >= AppConstants.desktopBreakpoint;

        return PopScope(
          canPop: appState.activeCollection == null && appState.navIndex == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (appState.activeCollection != null) {
              appState.closeCollection();
            } else if (appState.navIndex != 0) {
              appState.selectNav(0);
            }
          },
          child: Shortcuts(
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.space): _PlayPauseIntent(),
              SingleActivator(LogicalKeyboardKey.mediaPlayPause): _PlayPauseIntent(),
              SingleActivator(LogicalKeyboardKey.arrowRight, control: true): _NextTrackIntent(),
              SingleActivator(LogicalKeyboardKey.mediaTrackNext): _NextTrackIntent(),
              SingleActivator(LogicalKeyboardKey.arrowLeft, control: true): _PrevTrackIntent(),
              SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): _PrevTrackIntent(),
              SingleActivator(LogicalKeyboardKey.arrowUp, control: true): _VolumeUpIntent(),
              SingleActivator(LogicalKeyboardKey.arrowDown, control: true): _VolumeDownIntent(),
              SingleActivator(LogicalKeyboardKey.keyM, control: true): _MuteIntent(),
              SingleActivator(LogicalKeyboardKey.keyK, control: true): _FocusSearchIntent(),
              SingleActivator(LogicalKeyboardKey.keyF, control: true): _FocusSearchIntent(),
            },
            child: Actions(
              actions: <Type, Action<Intent>>{
                _PlayPauseIntent: CallbackAction<_PlayPauseIntent>(
                  onInvoke: (_) {
                    if (!_isTypingInTextField()) appState.player.togglePlayPause();
                    return null;
                  },
                ),
                _NextTrackIntent: CallbackAction<_NextTrackIntent>(
                  onInvoke: (_) {
                    appState.player.next();
                    return null;
                  },
                ),
                _PrevTrackIntent: CallbackAction<_PrevTrackIntent>(
                  onInvoke: (_) {
                    appState.player.previous();
                    return null;
                  },
                ),
                _VolumeUpIntent: CallbackAction<_VolumeUpIntent>(
                  onInvoke: (_) {
                    appState.player.setVolume(appState.player.volume + 0.08);
                    return null;
                  },
                ),
                _VolumeDownIntent: CallbackAction<_VolumeDownIntent>(
                  onInvoke: (_) {
                    appState.player.setVolume(appState.player.volume - 0.08);
                    return null;
                  },
                ),
                _MuteIntent: CallbackAction<_MuteIntent>(
                  onInvoke: (_) {
                    appState.player.toggleMute();
                    return null;
                  },
                ),
                _FocusSearchIntent: CallbackAction<_FocusSearchIntent>(
                  onInvoke: (_) {
                    appState.selectNav(1);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _searchFocusNode.requestFocus();
                    });
                    return null;
                  },
                ),
              },
              child: Focus(
                autofocus: true,
                child: isDesktop
                    ? _buildDesktopScaffold(appState, colors)
                    : _buildMobileScaffold(appState, colors),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopScaffold(AppState appState, SpotizenColors colors) {
    final track = appState.player.currentTrack;
    // A new song reopens the panel if it was closed.
    if (track?.id != _lastPanelTrackId) {
      _lastPanelTrackId = track?.id;
      if (track != null) _panelOpen = true;
    }
    final showPanel = track != null && _panelOpen && MediaQuery.sizeOf(context).width >= 1100;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                DesktopSidebar(appState: appState),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.border, width: 0.7),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _buildAnimatedMainView(appState),
                  ),
                ),
                if (showPanel)
                  DesktopNowPlayingPanel(
                    appState: appState,
                    onClose: () => setState(() => _panelOpen = false),
                  ),
              ],
            ),
          ),
          DesktopBottomPlayer(appState: appState),
        ],
      ),
    );
  }

  Widget _buildMobileScaffold(AppState appState, SpotizenColors colors) {
    final bottomIndex = appState.navIndex.clamp(0, 2);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: _buildAnimatedMainView(appState),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MobileMiniPlayer(appState: appState),
          Container(
            decoration: BoxDecoration(
              color: colors.sidebar,
              border: Border(top: BorderSide(color: colors.border, width: 0.7)),
            ),
            child: NavigationBar(
              height: 64,
              backgroundColor: colors.sidebar,
              indicatorColor: colors.accent.withValues(alpha: 0.18),
              selectedIndex: bottomIndex,
              onDestinationSelected: (i) => appState.selectNav(i),
              destinations: [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined, color: colors.textSecondary),
                  selectedIcon: Icon(Icons.home_rounded, color: colors.accent),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_outlined, color: colors.textSecondary),
                  selectedIcon: Icon(Icons.search_rounded, color: colors.accent),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined, color: colors.textSecondary),
                  selectedIcon: Icon(Icons.library_music_rounded, color: colors.accent),
                  label: 'Library',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
