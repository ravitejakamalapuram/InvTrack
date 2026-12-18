import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/settings/data/services/handover_share_files.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('handover_'));
  tearDown(() => temp.deleteSync(recursive: true));

  File make(String path, DateTime modified) {
    final f = File('${temp.path}/$path')..createSync(recursive: true);
    f.setLastModifiedSync(modified);
    return f;
  }

  test('sweeps old handover copies, also the share_plus one', () async {
    final now = DateTime(2026, 12, 13, 12);
    final old = now.subtract(const Duration(hours: 2));
    final fresh = now.subtract(const Duration(minutes: 5));
    final oldOwn = make('family_handover_sheet_1.pdf', old);
    final oldShared = make('share_plus/family_handover_sheet_1.pdf', old);
    final freshShared = make('share_plus/family_handover_sheet_2.pdf', fresh);
    final other = make('share_plus/statement.pdf', old);

    await HandoverShareFiles.sweep(temp, now);

    expect(oldOwn.existsSync(), isFalse);
    expect(oldShared.existsSync(), isFalse);
    // The receiving app may still be reading a fresh copy.
    expect(freshShared.existsSync(), isTrue);
    // Other files are not ours to delete.
    expect(other.existsSync(), isTrue);
  });

  test('a missing share_plus folder is fine', () async {
    await HandoverShareFiles.sweep(temp, DateTime.now());
  });

  test('new files carry the prefix the sweep looks for', () {
    final f = HandoverShareFiles.newFile(temp, DateTime(2026));
    expect(f.uri.pathSegments.last, startsWith(HandoverShareFiles.prefix));
  });
}
