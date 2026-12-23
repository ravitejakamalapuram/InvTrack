/// Sends the Share InvTrack picture: straight into WhatsApp, or through the
/// system share sheet. Both take a rendered PNG and the caption text.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const _channel = MethodChannel('com.invtracker/share');

/// Writes [png] to a temp file (own name per share, so one share's cleanup
/// never removes another's) for the receiving app and removes it later.
/// Android's receiver may still be reading when the call returns, so it is
/// deleted after a delay there.
Future<T> _withTempImage<T>(
  Uint8List png,
  Future<T> Function(File file) use,
) async {
  final dir = await getTemporaryDirectory();
  final file = File(
    '${dir.path}/invtrack_share_${DateTime.now().microsecondsSinceEpoch}.png',
  );
  await file.writeAsBytes(png, flush: true);
  try {
    return await use(file);
  } finally {
    Timer(const Duration(minutes: 2), () {
      try {
        if (file.existsSync()) file.deleteSync();
      } catch (e) {
        LoggerService.debug(
          'Failed to delete temporary share image',
          metadata: {'errorType': e.runtimeType.toString()},
        );
      }
    });
  }
}

/// Opens WhatsApp with the picture and [text] as its caption. False when
/// WhatsApp is missing or refuses (non-Android included).
Future<bool> shareImageToWhatsApp(Uint8List png, String text) async {
  if (!Platform.isAndroid) return false;
  try {
    return await _withTempImage(
      png,
      (file) async =>
          await _channel.invokeMethod<bool>('shareImageToWhatsApp', {
            'path': file.path,
            'text': text,
          }) ??
          false,
    );
  } catch (_) {
    return false;
  }
}

/// The system share sheet with [text], and the picture when there is one.
Future<void> shareViaSystemSheet(String text, {Uint8List? png}) async {
  if (png == null) {
    await SharePlus.instance.share(ShareParams(text: text));
    return;
  }
  await _withTempImage(
    png,
    (file) => SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: text,
      ),
    ),
  );
}
