import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/settings/widgets/settings_screen.dart';

void main() {
  const tree = 'content://com.android.externalstorage.documents/tree/';

  test('music folders resolve to local storage paths', () {
    expect(
      musicDirectoryPath(Uri.parse('${tree}primary%3AMy%20Music%2FRock')),
      '/storage/emulated/0/My Music/Rock',
    );
    expect(
      musicDirectoryPath(Uri.parse('${tree}ABCD-1234%3AMusic')),
      '/storage/ABCD-1234/Music',
    );
    final local = Uri.file('/Music');
    expect(musicDirectoryPath(local), local.toFilePath());
  });

  test('unsupported document providers fall back to manual entry', () {
    expect(
      () => musicDirectoryPath(Uri.parse('content://cloud/tree/music')),
      throwsUnsupportedError,
    );
  });
}
