import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/models/media_models.dart';
import '../../core/services/app_state.dart';
import '../../core/theme/spitizen_theme.dart';
import '../widgets/media_card.dart';
import '../widgets/track_tile.dart';

class SearchPage extends StatefulWidget {
  final AppState appState;
  final FocusNode? searchFocusNode;
  const SearchPage({super.key, required this.appState, this.searchFocusNode});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _ctrl = TextEditingController();
  Timer? _debounce;
  String _selectedFilter = 'all';
  bool _loading = false;
  String? _error;
  SearchResults _results = const SearchResults();

  static const _filters = [
    ('all', 'All'),
    ('songs', 'Songs'),
    ('artists', 'Artists'),
    ('albums', 'Albums'),
    ('playlists', 'Playlists'),
  ];

  static const _browseGenres = [
    'Lo-Fi Beats',
    'Synthwave',
    'Hip-Hop',
    'Rock Classics',
    'Electronic',
    'Acoustic Chill',
    'Workout',
    'Focus Instrumental',
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const SearchResults();
        _error = null;
        _loading = false;
      });
      return;
    }
    final delayMs = widget.appState.settings.dataSaverEnabled ? 650 : 400;
    _debounce = Timer(Duration(milliseconds: delayMs), () {
      _executeSearch(trimmed);
    });
  }

  Future<void> _executeSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.appState.api.search(trimmed, type: _selectedFilter);
      if (!mounted) return;

      setState(() {
        _results = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final colors = SpitizenColors.fromSettings(appState.settings);
    final query = _ctrl.text.trim();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Search',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctrl,
                focusNode: widget.searchFocusNode,
                onChanged: _onQueryChanged,
                onSubmitted: (val) {
                  final q = val.trim();
                  if (q.length >= 2) widget.appState.player.addRecentSearch(q);
                  _executeSearch(q);
                },
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Songs, artists, albums, or playlists...',
                  prefixIcon: Icon(Icons.search_rounded, color: colors.textSecondary),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _ctrl.clear();
                            _onQueryChanged('');
                          },
                        ),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _filters.map((f) {
                    final selected = _selectedFilter == f.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.$2),
                        selected: selected,
                        onSelected: (_) {
                          setState(() => _selectedFilter = f.$1);
                          if (query.isNotEmpty) _executeSearch(query);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody(colors, query)),
      ],
    );
  }

  Widget _buildBody(SpitizenColors colors, String query) {
    final appState = widget.appState;

    if (query.isEmpty) {
      final recents = appState.player.recentSearches;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          if (recents.isNotEmpty) ...[
            const Text('Recent Searches', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: recents.map((q) {
                return InputChip(
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 190),
                    child: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  onPressed: () {
                    _ctrl.text = q;
                    _executeSearch(q);
                  },
                  onDeleted: () => appState.player.removeRecentSearch(q),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
          ],
          const Text('Browse Moods & Genres', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _browseGenres.map((genre) {
              return ActionChip(
                avatar: Icon(Icons.music_note_rounded, size: 16, color: colors.accent),
                label: Text(genre),
                onPressed: () {
                  _ctrl.text = genre;
                  _executeSearch(genre);
                },
              );
            }).toList(),
          ),
        ],
      );
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 42, color: colors.accent),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary)),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _executeSearch(query),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry Search'),
              ),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 44, color: colors.textMuted),
            const SizedBox(height: 10),
            Text('No results found for "$query"', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Try another keyword or check Lavalink sources.', style: TextStyle(color: colors.textSecondary)),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
      children: [
        if (_results.songs.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Songs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          ...List.generate(
            _results.songs.length,
            (i) => TrackTile(
              track: _results.songs[i],
              appState: appState,
              contextQueue: _results.songs,
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (_results.artists.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Artists', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          SizedBox(
            height: 215,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _results.artists.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final a = _results.artists[i];
                return MediaCard(
                  title: a.name,
                  subtitle: 'Artist',
                  artworkUrl: a.artworkUrl,
                  appState: appState,
                  circular: true,
                  fallbackIcon: Icons.person_rounded,
                  onTap: () => appState.openCollection(
                    CollectionRoute(kind: CollectionKind.artist, title: a.name, id: a.id, artist: a),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (_results.albums.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Albums', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _results.albums.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final alb = _results.albums[i];
                return MediaCard(
                  title: alb.title,
                  subtitle: alb.artist,
                  artworkUrl: alb.artworkUrl,
                  appState: appState,
                  fallbackIcon: Icons.album_rounded,
                  onTap: () => appState.openCollection(
                    CollectionRoute(kind: CollectionKind.album, title: alb.title, id: alb.id, album: alb),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (_results.playlists.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Playlists', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _results.playlists.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final pl = _results.playlists[i];
                return MediaCard(
                  title: pl.name,
                  subtitle: '${pl.tracks.length} songs',
                  artworkUrl: pl.effectiveArtwork,
                  appState: appState,
                  fallbackIcon: Icons.queue_music_rounded,
                  onTap: () => appState.openCollection(
                    CollectionRoute(kind: CollectionKind.playlist, title: pl.name, id: pl.id, playlist: pl),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
