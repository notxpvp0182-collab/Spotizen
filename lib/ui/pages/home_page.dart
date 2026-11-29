import 'package:flutter/material.dart';
import '../../core/models/media_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/media_card.dart';
import '../widgets/spitizen_artwork.dart';
import '../widgets/track_tile.dart';

class HomePage extends StatefulWidget {
  final AppState appState;
  const HomePage({super.key, required this.appState});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ScrollController _scrollController = ScrollController();
  HomeFeed _feed = const HomeFeed();
  final List<Track> _infiniteTracks = [];
  bool _loading = true;
  bool _loadingMore = false;
  int _selectedCategory = 0;
  int _pageCursor = 0;

  static const _categories = [
    ('All', 'top global trending hits'),
    ('Trending', 'viral hits music'),
    ('Hindi & Bangla', 'best hindi bangla hits songs'),
    ('Chill', 'lofi chill relaxing beats'),
    ('Electronic', 'electronic synthwave edm hits'),
    ('Hip-Hop', 'hip hop rap hits'),
  ];

  static const _infiniteSeedQueries = [
    'bollywood romantic hits songs',
    'bangla popular songs hits',
    'global pop top hits',
    'acoustic chill songs',
    'late night drive music',
    'rock classics hits',
    'indie pop vibes',
    'workout energy music',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadHome();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _loading) return;
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 340) {
      _loadMoreTracks();
    }
  }

  Future<void> _loadHome({bool forceRefresh = false}) async {
    setState(() => _loading = true);
    try {
      final data = await widget.appState.api.fetchHome(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _feed = data;
        _infiniteTracks
          ..clear()
          ..addAll(data.popular)
          ..addAll(data.recommended.where((t) => !data.popular.any((p) => p.id == t.id)));
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _loadMoreTracks();
    }
  }

  Future<void> _selectCategory(int index) async {
    if (_selectedCategory == index) return;
    setState(() {
      _selectedCategory = index;
      _loading = true;
    });
    if (index == 0) {
      await _loadHome();
      return;
    }
    try {
      final query = _categories[index].$2;
      final res = await widget.appState.api.search(query, type: 'all');
      if (!mounted) return;
      setState(() {
        _infiniteTracks
          ..clear()
          ..addAll(res.songs);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMoreTracks() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final query = _infiniteSeedQueries[_pageCursor % _infiniteSeedQueries.length];
      _pageCursor++;
      final res = await widget.appState.api.search(query, type: 'songs');
      if (!mounted) return;
      final existingIds = _infiniteTracks.map((t) => t.id).toSet();
      final fresh = res.songs.where((t) => !existingIds.contains(t.id)).toList();
      setState(() {
        _infiniteTracks.addAll(fresh);
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpitizenColors.fromSettings(appState.settings);
    final player = appState.player;
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return RefreshIndicator(
      color: colors.accent,
      onRefresh: () => _loadHome(forceRefresh: true),
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: EdgeInsets.fromLTRB(isWide ? 24 : 16, 14, isWide ? 24 : 16, 130),
        children: [
          // Top Spotify-style Brand Bar (Red Logo + Spotizen)
          Row(
            children: [
              SpitizenLogo(size: 32, showWordmark: true, accent: colors.accent),
              const Spacer(),
              IconButton(
                tooltip: 'Search',
                icon: const Icon(Icons.search_rounded),
                onPressed: () => appState.selectNav(1),
              ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => appState.selectNav(3),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Spotify-style Category Filter Pills
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final active = _selectedCategory == i;
                return GestureDetector(
                  onTap: () => _selectCategory(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    decoration: BoxDecoration(
                      color: active ? colors.accent : colors.elevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: active ? colors.accent : colors.border,
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      _categories[i].$1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? Colors.white : colors.textPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),

          // Spotify 2-Column Quick Access Cards
          _SpotifyQuickGrid(appState: appState, quickPicks: _feed.quickPicks),
          const SizedBox(height: 24),

          if (_loading && _infiniteTracks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: colors.accent, strokeWidth: 2.8),
              ),
            ),

          // Made For You Carousel
          if (_selectedCategory == 0 && _feed.recommended.isNotEmpty) ...[
            const _SectionHeader(title: 'Made For You'),
            const SizedBox(height: 12),
            SizedBox(
              height: 218,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _feed.recommended.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (ctx, i) {
                  final track = _feed.recommended[i];
                  return MediaCard(
                    title: track.title,
                    subtitle: track.artist,
                    artworkUrl: track.artworkUrl,
                    appState: appState,
                    onTap: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: _feed.recommended),
                    ),
                    onPlay: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: _feed.recommended),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Recently Played Carousel
          if (_selectedCategory == 0 && player.recentlyPlayed.isNotEmpty) ...[
            _SectionHeader(
              title: 'Recently Played',
              onMore: () => appState.openCollection(
                const CollectionRoute(kind: CollectionKind.recentlyPlayed, title: 'Recently Played'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 218,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: player.recentlyPlayed.length.clamp(0, 12),
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (ctx, i) {
                  final track = player.recentlyPlayed[i];
                  return MediaCard(
                    title: track.title,
                    subtitle: track.artist,
                    artworkUrl: track.artworkUrl,
                    appState: appState,
                    onTap: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: player.recentlyPlayed),
                    ),
                    onPlay: () => playWithDataCheck(
                      ctx,
                      appState,
                      () => player.playTrack(track, contextQueue: player.recentlyPlayed),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Popular Artists Carousel
          if (_selectedCategory == 0 && _feed.artists.isNotEmpty) ...[
            const _SectionHeader(title: 'Popular Artists'),
            const SizedBox(height: 12),
            SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _feed.artists.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final artist = _feed.artists[i];
                  return MediaCard(
                    title: artist.name,
                    subtitle: 'Artist',
                    artworkUrl: artist.artworkUrl,
                    appState: appState,
                    circular: true,
                    fallbackIcon: Icons.person_rounded,
                    onTap: () => appState.openCollection(
                      CollectionRoute(
                        kind: CollectionKind.artist,
                        title: artist.name,
                        id: artist.id,
                        artist: artist,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Featured Albums Carousel
          if (_selectedCategory == 0 && _feed.albums.isNotEmpty) ...[
            const _SectionHeader(title: 'Featured Albums'),
            const SizedBox(height: 12),
            SizedBox(
              height: 218,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _feed.albums.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final album = _feed.albums[i];
                  return MediaCard(
                    title: album.title,
                    subtitle: album.artist,
                    artworkUrl: album.artworkUrl,
                    appState: appState,
                    fallbackIcon: Icons.album_rounded,
                    onTap: () => appState.openCollection(
                      CollectionRoute(
                        kind: CollectionKind.album,
                        title: album.title,
                        id: album.id,
                        album: album,
                      ),
                    ),
                    onPlay: album.tracks.isEmpty
                        ? null
                        : () => playWithDataCheck(
                              context,
                              appState,
                              () => player.playTracks(album.tracks),
                            ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Infinite Scrolling Song Stream
          if (_infiniteTracks.isNotEmpty) ...[
            _SectionHeader(
              title: _selectedCategory == 0
                  ? 'Trending & Non-Stop Stream'
                  : '${_categories[_selectedCategory].$1} Tracks',
            ),
            const SizedBox(height: 8),
            ...List.generate(
              _infiniteTracks.length,
              (i) => TrackTile(
                track: _infiniteTracks[i],
                appState: appState,
                contextQueue: _infiniteTracks,
                indexNumber: i,
              ),
            ),
          ],

          if (_loadingMore)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: colors.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpotifyQuickGrid extends StatelessWidget {
  final AppState appState;
  final List<Track> quickPicks;

  const _SpotifyQuickGrid({required this.appState, required this.quickPicks});

  @override
  Widget build(BuildContext context) {
    final colors = SpitizenColors.fromSettings(appState.settings);
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 1100 ? 3 : 2;

    final items = <({String title, String? art, IconData icon, VoidCallback onTap})>[
      (
        title: 'Liked Songs',
        art: appState.player.favorites.isNotEmpty ? appState.player.favorites.first.artworkUrl : null,
        icon: Icons.favorite_rounded,
        onTap: () => appState.openCollection(
              const CollectionRoute(kind: CollectionKind.favorites, title: 'Liked Songs'),
            ),
      ),
      (
        title: 'Recently Played',
        art: appState.player.recentlyPlayed.isNotEmpty
            ? appState.player.recentlyPlayed.first.artworkUrl
            : null,
        icon: Icons.history_rounded,
        onTap: () => appState.openCollection(
              const CollectionRoute(kind: CollectionKind.recentlyPlayed, title: 'Recently Played'),
            ),
      ),
      ...appState.player.playlists.take(2).map(
            (pl) => (
              title: pl.name,
              art: pl.effectiveArtwork,
              icon: Icons.queue_music_rounded,
              onTap: () => appState.openCollection(
                    CollectionRoute(
                      kind: CollectionKind.playlist,
                      title: pl.name,
                      id: pl.id,
                      playlist: pl,
                    ),
                  ),
            ),
          ),
      ...quickPicks.take(4).map(
            (t) => (
              title: t.title,
              art: t.artworkUrl,
              icon: Icons.music_note_rounded,
              onTap: () {
                playWithDataCheck(
                  context,
                  appState,
                  () => appState.player.playTrack(t, contextQueue: quickPicks),
                );
              },
            ),
          ),
    ];

    final visible = items.take(6).toList();

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: visible.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 56,
      ),
      itemBuilder: (_, i) {
        final item = visible[i];
        return Material(
          color: colors.card,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: item.onTap,
            child: Row(
              children: [
                if (item.art != null)
                  SpitizenArtwork(
                    url: item.art,
                    size: 56,
                    borderRadius: BorderRadius.zero,
                    appState: appState,
                  )
                else
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [colors.accent, colors.accent.withValues(alpha: 0.45)],
                      ),
                    ),
                    child: Icon(item.icon, color: Colors.white, size: 24),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  const _SectionHeader({required this.title, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
        if (onMore != null)
          TextButton(
            onPressed: onMore,
            child: const Text('Show all', style: TextStyle(fontSize: 12.5)),
          ),
      ],
    );
  }
}
