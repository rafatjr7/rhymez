/// The app's own view of a track — the row in the index database.
library;

/// One indexed track.
class LibraryTrack {
  const LibraryTrack({
    required this.id,
    required this.relPath,
    required this.fileName,
    this.ext,
    this.sizeBytes = 0,
    this.mtime = 0,
    this.durationMs,
    this.artist,
    this.album,
    this.title,
    this.artistKey,
    this.primaryArtist,
    this.parseVersion = 0,
    this.year,
    this.trackNo,
    this.genre,
    this.artworkPath,
    this.lyricsSource,
    this.lyricsSynced = false,
    this.lyricsPath,
    this.lyrics,
    this.matchConfidence = 0,
    this.needsReview = false,
    this.enrichmentTried = false,
    this.addedAt = 0,
    this.lastPlayedAt,
    this.playCount = 0,
  });

  final String id;
  final String relPath;
  final String fileName;
  final String? ext;
  final int sizeBytes;
  final double mtime;
  final int? durationMs;
  final String? artist;
  final String? album;
  final String? title;

  /// The normalised artist key. One artist page per key, however the name was
  /// spelled in the file.
  final String? artistKey;

  /// The artist the track is filed under when several are named.
  ///
  /// `Jazeek, Luciano, Miksu & Macloud` is filed under Jazeek; the others
  /// each get a page of their own.
  final String? primaryArtist;

  /// Which version of the naming rules read this track.
  ///
  /// When the rules change, the tracks are read again so the library catches
  /// up instead of keeping what it once guessed.
  final int parseVersion;

  final int? year;
  final int? trackNo;
  final String? genre;
  final String? artworkPath;
  final String? lyricsSource;
  final bool lyricsSynced;
  final String? lyricsPath;
  final String? lyrics;
  final double matchConfidence;
  final bool needsReview;

  /// True once the online lookups have been tried, so a song that has no
  /// artwork is not looked up again on every launch.
  final bool enrichmentTried;

  final double addedAt;
  final double? lastPlayedAt;
  final int playCount;

  String get displayTitle {
    final value = title?.trim();
    return value != null && value.isNotEmpty ? value : fileName;
  }

  String get displayArtist {
    final value = artist?.trim();
    return value != null && value.isNotEmpty ? value : 'Unknown Artist';
  }

  String get displayAlbum {
    final value = album?.trim();
    return value != null && value.isNotEmpty ? value : 'Unknown Album';
  }

  Duration? get duration =>
      durationMs == null ? null : Duration(milliseconds: durationMs!);

  bool get hasArtwork => artworkPath != null && artworkPath!.isNotEmpty;
  bool get hasLyrics => lyrics != null && lyrics!.trim().isNotEmpty;
  bool get hasArtist => artist != null && artist!.trim().isNotEmpty;
  bool get hasTitle => title != null && title!.trim().isNotEmpty;

  Map<String, Object?> toRow() => {
    'id': id,
    'relPath': relPath,
    'fileName': fileName,
    'ext': ext,
    'sizeBytes': sizeBytes,
    'mtime': mtime,
    'durationMs': durationMs,
    'artist': artist,
    'album': album,
    'title': title,
    'artistKey': artistKey,
    'primaryArtist': primaryArtist,
    'parseVersion': parseVersion,
    'year': year,
    'trackNo': trackNo,
    'genre': genre,
    'artworkPath': artworkPath,
    'lyricsSource': lyricsSource,
    'lyricsSynced': lyricsSynced ? 1 : 0,
    'lyricsPath': lyricsPath,
    'lyrics': lyrics,
    'matchConfidence': matchConfidence,
    'needsReview': needsReview ? 1 : 0,
    'enrichmentTried': enrichmentTried ? 1 : 0,
    'addedAt': addedAt,
    'lastPlayedAt': lastPlayedAt,
    'playCount': playCount,
  };

  /// A copy with some fields changed.
  LibraryTrack copyWith({
    String? title,
    String? artist,
    String? album,
    int? year,
    String? artworkPath,
    String? lyricsSource,
    bool? lyricsSynced,
    String? lyricsPath,
    String? lyrics,
    double? matchConfidence,
    bool? needsReview,
    bool? enrichmentTried,
    String? artistKey,
    String? primaryArtist,
    int? parseVersion,
  }) {
    return LibraryTrack(
      id: id,
      relPath: relPath,
      fileName: fileName,
      ext: ext,
      sizeBytes: sizeBytes,
      mtime: mtime,
      durationMs: durationMs,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      title: title ?? this.title,
      artistKey: artistKey ?? this.artistKey,
      primaryArtist: primaryArtist ?? this.primaryArtist,
      parseVersion: parseVersion ?? this.parseVersion,
      year: year ?? this.year,
      trackNo: trackNo,
      genre: genre,
      artworkPath: artworkPath ?? this.artworkPath,
      lyricsSource: lyricsSource ?? this.lyricsSource,
      lyricsSynced: lyricsSynced ?? this.lyricsSynced,
      lyricsPath: lyricsPath ?? this.lyricsPath,
      lyrics: lyrics ?? this.lyrics,
      matchConfidence: matchConfidence ?? this.matchConfidence,
      needsReview: needsReview ?? this.needsReview,
      enrichmentTried: enrichmentTried ?? this.enrichmentTried,
      addedAt: addedAt,
      lastPlayedAt: lastPlayedAt,
      playCount: playCount,
    );
  }

  factory LibraryTrack.fromRow(Map<String, Object?> row) => LibraryTrack(    id: row['id']! as String,
    relPath: row['relPath']! as String,
    fileName: row['fileName']! as String,
    ext: row['ext'] as String?,
    sizeBytes: (row['sizeBytes'] as int?) ?? 0,
    mtime: (row['mtime'] as num?)?.toDouble() ?? 0,
    durationMs: row['durationMs'] as int?,
    artist: row['artist'] as String?,
    album: row['album'] as String?,
    title: row['title'] as String?,
    artistKey: row['artistKey'] as String?,
    primaryArtist: row['primaryArtist'] as String?,
    parseVersion: (row['parseVersion'] as int?) ?? 0,
    year: row['year'] as int?,
    trackNo: row['trackNo'] as int?,
    genre: row['genre'] as String?,
    artworkPath: row['artworkPath'] as String?,
    lyricsSource: row['lyricsSource'] as String?,
    lyricsSynced: (row['lyricsSynced'] as int?) == 1,
    lyricsPath: row['lyricsPath'] as String?,
    lyrics: row['lyrics'] as String?,
    matchConfidence: (row['matchConfidence'] as num?)?.toDouble() ?? 0,
    needsReview: (row['needsReview'] as int?) == 1,
    enrichmentTried: (row['enrichmentTried'] as int?) == 1,
    addedAt: (row['addedAt'] as num?)?.toDouble() ?? 0,
    lastPlayedAt: (row['lastPlayedAt'] as num?)?.toDouble(),
    playCount: (row['playCount'] as int?) ?? 0,
  );
}

/// One artist page.
class ArtistSummary {
  const ArtistSummary({
    required this.key,
    required this.name,
    required this.trackCount,
  });

  final String key;
  final String name;
  final int trackCount;
}

/// One album.
class AlbumSummary {
  const AlbumSummary({
    required this.name,
    required this.artist,
    required this.trackCount,
  });

  final String name;
  final String? artist;
  final int trackCount;
}
