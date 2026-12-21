import 'dart:io';
import 'package:file/file.dart' as fs;
import 'package:file/local.dart';

// audio_metadata_reader 1.4.2 opens format probes without closing them.
// On Windows even a completed read can then prevent a rename or deletion.
T withTagFile<T>(File source, T Function(File) action) {
  final file = _TagFile(source);
  try {
    return action(file);
  } finally {
    for (final reader in file.readers) {
      try {
        reader.closeSync();
      } on FileSystemException {
        // A parser may have closed its own handle already.
      }
    }
  }
}

class _TagFile extends fs.ForwardingFileSystemEntity<fs.File, File>
    with fs.ForwardingFile {
  _TagFile(this.delegate);
  @override
  final File delegate;
  final readers = <RandomAccessFile>[];
  @override
  final fileSystem = const LocalFileSystem();
  @override
  fs.File wrapFile(File delegate) => _TagFile(delegate);
  @override
  fs.Directory wrapDirectory(Directory delegate) =>
      fileSystem.directory(delegate.path);
  @override
  fs.Link wrapLink(Link delegate) => fileSystem.link(delegate.path);
  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) {
    final handle = delegate.openSync(mode: mode);
    if (mode == FileMode.read) readers.add(handle);
    return handle;
  }
}
