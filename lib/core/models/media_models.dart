class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String? artworkUrl;
  final Duration duration;
  final String? uri;
  final String? encoded;
  final String sourceName;
  final String? isrc;
  final String? streamQuality;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.album = 'Single',
    this.artworkUrl,
    this.duration = Duration.zero,
    this.uri,
    this.encoded,
    this.sourceName = 'lavalink',
    this.isrc,
    this.streamQuality,
  });

  String get formattedDuration {
    final totalSeconds = duration.inSeconds;
    if (totalSeconds <= 0) return '0:00';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final s = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$s';
    }
    return '$minutes:$s';
  }

  Track copyWith({
    String? title,
    String? artist,
    String? album,
    String? artworkUrl,
    Duration? duration,
    String? uri,
    String? encoded,
    String? sourceName,
    String? isrc,
    String? streamQuality,
  }) {
    return Track(
      id: id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      duration: duration ?? this.duration,
      uri: uri ?? this.uri,
      encoded: encoded ?? this.encoded,
      sourceName: sourceName ?? this.sourceName,
      isrc: isrc ?? this.isrc,
      streamQuality: streamQuality ?? this.streamQuality,
    );
  }

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Unknown Title').toString(),
      artist: (json['artist'] ?? 'Unknown Artist').toString(),
      album: (json['album'] ?? 'Single').toString(),
      artworkUrl: json['artworkUrl']?.toString(),
      duration: Duration(milliseconds: (json['durationMs'] as num?)?.toInt() ?? 0),
      uri: json['uri']?.toString(),
      encoded: json['encoded']?.toString(),
      sourceName: (json['sourceName'] ?? 'lavalink').toString(),
      isrc: json['isrc']?.toString(),
      streamQuality: json['streamQuality']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'artworkUrl': artworkUrl,
        'durationMs': duration.inMilliseconds,
        'uri': uri,
        'encoded': encoded,
        'sourceName': sourceName,
        'isrc': isrc,
        'streamQuality': streamQuality,
      };
}

class AlbumItem {
  final String id;
  final String title;
  final String artist;
  final String? artworkUrl;
  final int trackCount;
  final List<Track> tracks;

  const AlbumItem({
    required this.id,
    required this.title,
    required this.artist,
    this.artworkUrl,
    this.trackCount = 0,
    this.tracks = const [],
  });

  factory AlbumItem.fromJson(Map<String, dynamic> json) {
    final parsedTracks = (json['tracks'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(Track.fromJson)
        .toList();
    return AlbumItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Album').toString(),
      artist: (json['artist'] ?? 'Unknown Artist').toString(),
      artworkUrl: json['artworkUrl']?.toString(),
      trackCount: (json['trackCount'] as num?)?.toInt() ?? parsedTracks.length,
      tracks: parsedTracks,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'artworkUrl': artworkUrl,
        'trackCount': trackCount,
        'tracks': tracks.map((t) => t.toJson()).toList(),
      };
}

class ArtistItem {
  final String id;
  final String name;
  final String? artworkUrl;
  final List<Track> topTracks;
  final List<AlbumItem> albums;

  const ArtistItem({
    required this.id,
    required this.name,
    this.artworkUrl,
    this.topTracks = const [],
    this.albums = const [],
  });

  factory ArtistItem.fromJson(Map<String, dynamic> json) {
    return ArtistItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Unknown Artist').toString(),
      artworkUrl: json['artworkUrl']?.toString(),
      topTracks: (json['topTracks'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(),
      albums: (json['albums'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(AlbumItem.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'artworkUrl': artworkUrl,
        'topTracks': topTracks.map((t) => t.toJson()).toList(),
        'albums': albums.map((a) => a.toJson()).toList(),
      };
}

class PlaylistItem {
  final String id;
  final String name;
  final String description;
  final String? artworkUrl;
  final List<Track> tracks;
  final bool isUserCreated;
  final DateTime updatedAt;

  const PlaylistItem({
    required this.id,
    required this.name,
    this.description = '',
    this.artworkUrl,
    this.tracks = const [],
    this.isUserCreated = true,
    required this.updatedAt,
  });

  String? get effectiveArtwork =>
      artworkUrl ?? (tracks.isNotEmpty ? tracks.first.artworkUrl : null);

  PlaylistItem copyWith({
    String? name,
    String? description,
    String? artworkUrl,
    List<Track>? tracks,
    DateTime? updatedAt,
  }) {
    return PlaylistItem(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      tracks: tracks ?? this.tracks,
      isUserCreated: isUserCreated,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  factory PlaylistItem.fromJson(Map<String, dynamic> json) {
    return PlaylistItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Playlist').toString(),
      description: (json['description'] ?? '').toString(),
      artworkUrl: json['artworkUrl']?.toString(),
      tracks: (json['tracks'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(),
      isUserCreated: json['isUserCreated'] as bool? ?? true,
      updatedAt: DateTime.tryParse((json['updatedAt'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'artworkUrl': artworkUrl,
        'tracks': tracks.map((t) => t.toJson()).toList(),
        'isUserCreated': isUserCreated,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

class HomeFeed {
  final List<Track> quickPicks;
  final List<Track> recommended;
  final List<Track> popular;
  final List<AlbumItem> albums;
  final List<ArtistItem> artists;
  final List<PlaylistItem> playlists;
  final bool fromCache;

  const HomeFeed({
    this.quickPicks = const [],
    this.recommended = const [],
    this.popular = const [],
    this.albums = const [],
    this.artists = const [],
    this.playlists = const [],
    this.fromCache = false,
  });

  bool get isEmpty =>
      quickPicks.isEmpty && recommended.isEmpty && popular.isEmpty && albums.isEmpty;

  factory HomeFeed.fromJson(Map<String, dynamic> json) {
    return HomeFeed(
      quickPicks: (json['quickPicks'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(),
      recommended: (json['recommended'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(),
      popular: (json['popular'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(),
      albums: (json['albums'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(AlbumItem.fromJson)
          .toList(),
      artists: (json['artists'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ArtistItem.fromJson)
          .toList(),
      playlists: (json['playlists'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PlaylistItem.fromJson)
          .toList(),
      fromCache: json['fromCache'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'quickPicks': quickPicks.map((t) => t.toJson()).toList(),
        'recommended': recommended.map((t) => t.toJson()).toList(),
        'popular': popular.map((t) => t.toJson()).toList(),
        'albums': albums.map((a) => a.toJson()).toList(),
        'artists': artists.map((a) => a.toJson()).toList(),
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'fromCache': fromCache,
      };
}

class SearchResults {
  final List<Track> songs;
  final List<ArtistItem> artists;
  final List<AlbumItem> albums;
  final List<PlaylistItem> playlists;

  const SearchResults({
    this.songs = const [],
    this.artists = const [],
    this.albums = const [],
    this.playlists = const [],
  });

  bool get isEmpty =>
      songs.isEmpty && artists.isEmpty && albums.isEmpty && playlists.isEmpty;

  factory SearchResults.fromJson(Map<String, dynamic> json) {
    return SearchResults(
      songs: (json['songs'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(),
      artists: (json['artists'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ArtistItem.fromJson)
          .toList(),
      albums: (json['albums'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(AlbumItem.fromJson)
          .toList(),
      playlists: (json['playlists'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PlaylistItem.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'songs': songs.map((t) => t.toJson()).toList(),
        'artists': artists.map((a) => a.toJson()).toList(),
        'albums': albums.map((a) => a.toJson()).toList(),
        'playlists': playlists.map((p) => p.toJson()).toList(),
      };
}
