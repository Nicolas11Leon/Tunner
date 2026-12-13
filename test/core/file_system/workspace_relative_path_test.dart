import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/file_system/domain/workspace_relative_path.dart';

void main() {
  group('WorkspaceRelativePath', () {
    test('canonicalizes relative, rooted, and Windows-separated paths', () {
      expect(
        WorkspaceRelativePath.parse('Folder/take.wav').value,
        'Folder/take.wav',
      );
      expect(
        WorkspaceRelativePath.parse(r'Folder\take.wav').value,
        'Folder/take.wav',
      );
      expect(
        WorkspaceRelativePath.parse('/Folder/take.wav').rooted,
        '/Folder/take.wav',
      );
    });

    test('allows root only when requested', () {
      expect(WorkspaceRelativePath.parse('/', allowRoot: true).value, isEmpty);
      expect(() => WorkspaceRelativePath.parse('/'), throwsArgumentError);
    });

    test('rejects traversal, dot segments, drive, UNC, and NUL', () {
      for (final input in [
        '../escape',
        'a/./b',
        r'C:\escape',
        r'\\server\share',
        'bad\x00name',
      ]) {
        expect(
          () => WorkspaceRelativePath.parse(input),
          throwsArgumentError,
          reason: input,
        );
      }
    });
  });
}
