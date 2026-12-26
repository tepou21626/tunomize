import 'models/track.dart';

enum FieldSwap {
  titleArtist('Title ↔ Artist'),
  artistAlbum('Artist ↔ Album'),
  titleAlbum('Title ↔ Album');

  const FieldSwap(this.label);
  final String label;

  void apply(Track draft) {
    final album = draft.album;
    switch (this) {
      case titleArtist:
        final title = draft.title;
        draft.title = draft.artist;
        draft.artist = title;
      case artistAlbum:
        draft.album = draft.artist;
        draft.artist = album ?? '';
      case titleAlbum:
        draft.album = draft.title;
        draft.title = album ?? '';
    }
  }
}

final _spaces = RegExp(r'\s+');
final _pathSeparator = RegExp(r'[/\\]');
final _audioExtension = RegExp(
  r'\.(mp3|flac|ogg|wav|m4a)$',
  caseSensitive: false,
);
final _prefix = RegExp(r'^\d{1,3}(?: - |[.)] )');
String _stem(String path) => path
    .split(_pathSeparator)
    .last
    .replaceFirst(_audioExtension, '')
    .replaceFirst(_prefix, '');
String _key(String? value) =>
    (value ?? '').trim().toLowerCase().replaceAll(_spaces, ' ');

FieldSwap? suggestedSwap(Track song) {
  if (!song.path.contains(' - ')) return null;
  final stem = _key(_stem(song.path));
  final artist = _key(song.artist),
      title = _key(song.title),
      album = _key(song.album);
  if (artist.isEmpty || title.isEmpty || stem == '$artist - $title') {
    return null;
  }
  if (stem == '$title - $artist') return FieldSwap.titleArtist;
  if (album.isNotEmpty) {
    if (stem == '$album - $title') return FieldSwap.artistAlbum;
    if (stem == '$artist - $album') return FieldSwap.titleAlbum;
  }
  return null;
}

enum HealthIssue {
  swapped('Possible field swaps'),
  title('Missing title'),
  artist('Missing artist'),
  variants('Artist spacing or capitalization variants'),
  album('Missing album'),
  number('Missing track number'),
  gaps('Albums with gaps in track numbers'),
  genre('Missing genre'),
  year('Missing year'),
  unavailable('Unavailable files'),
  embedded('Missing MP3 title or artist tags'),
  artwork('Missing artwork'),
  lyrics('Missing LRC files'),
  error('File check failed');

  const HealthIssue(this.label);
  final String label;
}

typedef Findings = Map<HealthIssue, List<Track>>;

/// Infer both names only when the filename is unambiguous. Leave every
/// populated field alone so a filename can never silently replace a tag.
({String title, String artist})? suggestedNames(Track song) {
  final stem = _stem(song.path);
  final parts = stem.split(' - ').map((s) => s.trim()).toList();
  if (parts.length != 2 ||
      parts.any((p) => p.isEmpty) ||
      int.tryParse(parts.first) != null) {
    return null;
  }
  final titleMissing = const {
    '',
    'untitled',
    'unknown title',
  }.contains(_key(song.title));
  final artistMissing = const {
    '',
    'unknown artist',
    'unkown artist',
    '<unknown>',
  }.contains(_key(song.artist));
  if (!titleMissing && !artistMissing) return null;
  if (!titleMissing && _key(song.title) != _key(parts.last)) return null;
  if (!artistMissing && _key(song.artist) != _key(parts.first)) return null;
  return (
    title: titleMissing ? parts.last : song.title,
    artist: artistMissing ? parts.first : song.artist,
  );
}

Findings inspectLibrary(List<Track> songs) {
  final results = <HealthIssue, List<Track>>{};
  final variants = <String, Set<String>>{};
  final discs = <(String, String, int), List<Track>>{};
  for (final song in songs) {
    void flag(HealthIssue issue) => (results[issue] ??= []).add(song);
    if (suggestedSwap(song) != null) flag(HealthIssue.swapped);
    if (const {'', 'untitled', 'unknown title'}.contains(_key(song.title))) {
      flag(HealthIssue.title);
    }
    final artist = _key(song.artist);
    if (const {
      '',
      'unknown artist',
      'unkown artist',
      '<unknown>',
    }.contains(artist)) {
      flag(HealthIssue.artist);
    } else {
      (variants[artist] ??= {}).add(song.artist);
    }
    final album = _key(song.album);
    if (const {'', 'unknown album', '<unknown>'}.contains(album)) {
      flag(HealthIssue.album);
    } else if ((song.trackNumber ?? 0) > 0) {
      (discs[(artist, album, song.albumDisc)] ??= []).add(song);
    }
    if ((song.trackNumber ?? 0) <= 0) flag(HealthIssue.number);
    if (!(song.genres?.any((g) => g.trim().isNotEmpty) ?? false)) {
      flag(HealthIssue.genre);
    }
    if (song.year == null) flag(HealthIssue.year);
  }
  for (final song in songs) {
    if ((variants[_key(song.artist)]?.length ?? 0) > 1) {
      (results[HealthIssue.variants] ??= []).add(song);
    }
  }
  for (final tracks in discs.values) {
    final numbers = tracks.map((t) => t.trackNumber!).toSet();
    if (numbers.length > 1 && numbers.any((n) => n > numbers.length)) {
      (results[HealthIssue.gaps] ??= []).addAll(tracks);
    }
  }
  return results;
}
