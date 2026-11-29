import 'package:flutter/material.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/spitizen_artwork.dart';
import '../widgets/track_tile.dart';

class DesktopSidebar extends StatelessWidget {
  final AppState appState;
  const DesktopSidebar({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    final colors = SpitizenColors.fromSettings(appState.settings);
    final playlists = appState.player.playlists;

    return Container(
      width: 248,
      color: colors.sidebar,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: SpitizenLogo(size: 30, accent: colors.accent),
          ),
          const SizedBox(height: 14),
          _NavItem(
            icon: Icons.home_rounded,
            label: 'Home',
            selected: appState.navIndex == 0 && appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(0),
          ),
          _NavItem(
            icon: Icons.search_rounded,
            label: 'Search',
            selected: appState.navIndex == 1 && appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(1),
          ),
          _NavItem(
            icon: Icons.library_music_rounded,
            label: 'Your Library',
            selected: appState.navIndex == 2 && appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(2),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Divider(height: 1),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Text(
                  'LIBRARY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: colors.textMuted,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Create Playlist',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.add_rounded, size: 19, color: colors.textSecondary),
                  onPressed: () => showCreatePlaylistDialog(context, appState),
                ),
              ],
            ),
          ),
          _NavItem(
            icon: Icons.download_done_rounded,
            label: 'Downloads',
            selected: appState.navIndex == 2 &&
                appState.libraryTabIndex == 1 &&
                appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(2, libraryTab: 1),
          ),
          _NavItem(
            icon: Icons.audio_file_rounded,
            label: 'Local Music',
            selected: appState.navIndex == 2 &&
                appState.libraryTabIndex == 2 &&
                appState.activeCollection == null,
            colors: colors,
            onTap: () {
              appState.selectNav(2, libraryTab: 2);
              if (appState.localMusic.localTracks.isEmpty && !appState.localMusic.isScanning) {
                appState.localMusic.scanLocalMusic();
              }
            },
          ),
          _NavItem(
            icon: Icons.favorite_rounded,
            label: 'Favorites',
            selected: appState.activeCollection?.kind == CollectionKind.favorites,
            colors: colors,
            onTap: () => appState.openCollection(
              const CollectionRoute(kind: CollectionKind.favorites, title: 'Favorites'),
            ),
          ),
          _NavItem(
            icon: Icons.history_rounded,
            label: 'Recently Played',
            selected: appState.activeCollection?.kind == CollectionKind.recentlyPlayed,
            colors: colors,
            onTap: () => appState.openCollection(
              const CollectionRoute(kind: CollectionKind.recentlyPlayed, title: 'Recently Played'),
            ),
          ),
          _NavItem(
            icon: Icons.album_rounded,
            label: 'Albums',
            selected: appState.navIndex == 2 &&
                appState.libraryTabIndex == 5 &&
                appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(2, libraryTab: 5),
          ),
          _NavItem(
            icon: Icons.person_rounded,
            label: 'Artists',
            selected: appState.navIndex == 2 &&
                appState.libraryTabIndex == 6 &&
                appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(2, libraryTab: 6),
          ),
          _NavItem(
            icon: Icons.queue_music_rounded,
            label: 'Playlists',
            selected: appState.navIndex == 2 &&
                appState.libraryTabIndex == 0 &&
                appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(2, libraryTab: 0),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.builder(
              itemCount: playlists.length,
              itemBuilder: (_, i) {
                final pl = playlists[i];
                final active = appState.activeCollection?.id == pl.id;
                return ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  selected: active,
                  selectedTileColor: colors.accent.withValues(alpha: 0.14),
                  title: Text(
                    pl.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: active ? colors.accent : colors.textSecondary,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  onTap: () => appState.openCollection(
                    CollectionRoute(
                      kind: CollectionKind.playlist,
                      title: pl.name,
                      id: pl.id,
                      playlist: pl,
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 6),
          _NavItem(
            icon: Icons.settings_outlined,
            label: 'Settings',
            selected: appState.navIndex == 3 && appState.activeCollection == null,
            colors: colors,
            onTap: () => appState.selectNav(3),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final SpitizenColors colors;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? colors.accent.withValues(alpha: 0.15) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 20, color: selected ? colors.accent : colors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? colors.accent : colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
