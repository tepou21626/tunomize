enum TrackEditStatus { VIEW, EDIT }

class Utils {}

class SqlUtils {
  static const String SQL_TABLE_TRACKS = 'tracks';
  static const String SQL_TABLE_ARTISTS = 'artists';
  static const String SQL_TABLE_ALBUMS = 'albums';
  static const String SQL_TABLE_MUSIC_DIRECTORIES = 'music_directories';
  static const String SQL_TABLE_PLAYLISTS = 'playlists';
  static const String SQL_TABLE_PLAYLIST_TRACKS = 'playlist_tracks';

  static const String SQL_COMMAND_CREATE_TRACKS_TABLE = """ 
    CREATE TABLE IF NOT EXISTS tracks
    (
      id INTEGER PRIMARY KEY,
      path TEXT UNIQUE,
      modifiedAt INTEGER, tags TEXT,
      addedAt INTEGER,
      inLibrary INTEGER NOT NULL DEFAULT 1
    );
  """;

  static const String SQL_COMMAND_MIGRATE_TRACKS_V2 = """
    ALTER TABLE tracks ADD COLUMN modifiedAt INTEGER;
  """;

  static const String SQL_COMMAND_CREATE_ARTISTS_TABLE = """
    CREATE TABLE IF NOT EXISTS artists
    (
      name TEXT PRIMARY KEY,
      image BLOB
    );
  """;

  static const String SQL_COMMAND_CREATE_ALBUMS_TABLE = """
    CREATE TABLE IF NOT EXISTS albums
    (
      name TEXT PRIMARY KEY,
      image BLOB
    );
  """;

  static const String SQL_COMMAND_CREATE_TRACK_METADATA_TABLE = """
    CREATE TABLE IF NOT EXISTS trackMetadata
    (
      trackId INTEGER PRIMARY KEY,
      title TEXT,
      artistName TEXT,
      albumName TEXT,
      year INTEGER,
      trackNumber INTEGER,
      discNumber INTEGER,
      durationMicros INTEGER,
      genres TEXT,
      playCount INTEGER NOT NULL DEFAULT 0
    );
  """;

  static const String SQL_COMMAND_CREATE_MUSIC_DIRECTORIES_TABLE = """ 
    CREATE TABLE IF NOT EXISTS music_directories
    (
      id INTEGER PRIMARY KEY,
      path TEXT
    );
  """;

  static const String SQL_COMMAND_CREATE_PLAYLISTS_TABLE = """
    CREATE TABLE IF NOT EXISTS playlists (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, image BLOB);
  """;

  static const String SQL_COMMAND_CREATE_PLAYLIST_TRACKS_TABLE = """
    CREATE TABLE IF NOT EXISTS playlist_tracks (playlistId INTEGER NOT NULL, trackPath TEXT NOT NULL, position INTEGER NOT NULL, PRIMARY KEY (playlistId, position), UNIQUE (playlistId, trackPath));
  """;

  static const String SQL_COMMAND_DROP_TRACKS_TABLE = """
    DROP TABLE IF EXISTS tracks;
  """;

  static const String SQL_COMMAND_DROP_ARTISTS_TABLE = """
    DROP TABLE IF EXISTS artists;
  """;

  static const String SQL_COMMAND_DROP_ALBUMS_TABLE = """
    DROP TABLE IF EXISTS albums;
  """;

  static const String SQL_COMMAND_DROP_TRACK_METADATA_TABLE = """
    DROP TABLE IF EXISTS trackMetadata;
  """;

  static const String SQL_COMMAND_DROP_MUSIC_DIRECTORIES_TABLE = """
    DROP TABLE IF EXISTS music_directories;
  """;
  static const String SQL_COMMAND_DROP_PLAYLIST_TRACKS_TABLE =
      "DROP TABLE IF EXISTS playlist_tracks;";
  static const String SQL_COMMAND_DROP_PLAYLISTS_TABLE =
      "DROP TABLE IF EXISTS playlists;";
}
