import 'dart:io';

/// The temporary files of the family handover PDF.
///
/// The screen deletes its own file once the share sheet returns. On Android
/// `share_plus` shares a copy in `<cache>/share_plus`, which the receiving
/// app may still be reading then, so that copy is swept later: the next time
/// the screen opens or a sheet is made, once it is an hour old.
abstract final class HandoverShareFiles {
  static const prefix = 'family_handover_sheet_';
  static const keepFor = Duration(hours: 1);

  static File newFile(Directory temp, DateTime now) =>
      File('${temp.path}/$prefix${now.millisecondsSinceEpoch}.pdf');

  /// Deletes handover PDFs older than [keepFor] in [temp] and in its
  /// `share_plus` folder. Never throws: a file in use stays for next time.
  static Future<void> sweep(Directory temp, DateTime now) async {
    for (final dir in [temp, Directory('${temp.path}/share_plus')]) {
      try {
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync()) {
          final name = entity.uri.pathSegments.last;
          if (entity is! File ||
              !name.startsWith(prefix) ||
              !name.endsWith('.pdf')) {
            continue;
          }
          try {
            if (now.difference(entity.lastModifiedSync()) >= keepFor) {
              await entity.delete();
            }
          } on FileSystemException {
            // Try again next time.
          }
        }
      } on FileSystemException {
        // Try again next time.
      }
    }
  }
}
