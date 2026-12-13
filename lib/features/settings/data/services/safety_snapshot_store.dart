import 'dart:io';
import 'dart:typed_data';

import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:path/path.dart' as path;

/// Why a safety snapshot was taken. Only these names reach the file name; they
/// say what the user was about to do, never what the data held.
enum SafetySnapshotReason {
  /// A Replace import (also used when a snapshot is restored).
  replaceImport,

  /// One investment was about to be deleted.
  deleteInvestment,

  /// Several investments were about to be deleted.
  deleteInvestments,
}

/// A snapshot kept on this device.
class SafetySnapshot {
  const SafetySnapshot({
    required this.path,
    required this.createdAt,
    required this.reason,
  });

  final String path;
  final DateTime createdAt;
  final SafetySnapshotReason reason;
}

/// Keeps the newest [keep] export ZIPs per account (plus the newest one taken
/// before a Replace import) in app-private storage
/// under `<base>/safety_snapshots/<ownerId>`, so a Replace import or a delete
/// can be undone.
///
/// A snapshot holds the person's whole portfolio, so it is listed, read and
/// deleted only by its owner. Android Auto Backup is off for this app, so the
/// files stay on the device. They are removed on sign-out and account
/// deletion.
class SafetySnapshotStore {
  SafetySnapshotStore(this._baseDirectory, {this.keep = 5});

  final Future<Directory> Function() _baseDirectory;

  /// How many snapshots an account keeps; older ones are deleted on save.
  final int keep;

  static const _folder = 'safety_snapshots';
  static final _validOwnerId = RegExp(r'^[A-Za-z0-9_-]+$');
  static final _fileName = RegExp(r'^snapshot_(\d+)_([A-Za-z]+)\.zip$');

  Future<Directory> _ownerDirectory(String ownerId) async {
    if (!_validOwnerId.hasMatch(ownerId)) {
      throw ArgumentError.value(ownerId, 'ownerId', 'Not a valid user id');
    }
    return Directory(
      path.join((await _baseDirectory()).path, _folder, ownerId),
    );
  }

  /// Same as the guest backup store: errors reach Crashlytics, so the
  /// exception names no path and keeps no cause.
  Future<T> _guard<T>(String operation, Future<T> Function() body) async {
    try {
      return await body();
    } on FileSystemException catch (e, st) {
      throw DataException(
        userMessage: 'Could not access the saved copies on this device.',
        technicalMessage:
            'Safety snapshot $operation failed (os error ${e.osError?.errorCode})',
        stackTrace: st,
      );
    }
  }

  Future<SafetySnapshot> save(
    Uint8List bytes, {
    required String ownerId,
    required SafetySnapshotReason reason,
    DateTime? now,
    bool prune = true,
  }) async {
    final directory = await _ownerDirectory(ownerId);
    final createdAt = (now ?? DateTime.now()).toUtc();
    final saved = await _guard('save', () async {
      await directory.create(recursive: true);
      final file = File(
        path.join(
          directory.path,
          'snapshot_${createdAt.microsecondsSinceEpoch}_${reason.name}.zip',
        ),
      );
      // A crash mid-write must not leave a truncated file that looks whole.
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
      return SafetySnapshot(
        path: file.path,
        createdAt: createdAt,
        reason: reason,
      );
    });
    if (prune) await _prune(ownerId);
    return saved;
  }

  /// The owner's snapshots, newest first.
  Future<List<SafetySnapshot>> list({required String ownerId}) async {
    final directory = await _ownerDirectory(ownerId);
    return _guard('list', () async {
      if (!await directory.exists()) return const [];
      final snapshots = <SafetySnapshot>[];
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final match = _fileName.firstMatch(path.basename(entity.path));
        if (match == null) continue;
        final reason = SafetySnapshotReason.values
            .where((r) => r.name == match.group(2))
            .firstOrNull;
        if (reason == null) continue;
        snapshots.add(
          SafetySnapshot(
            path: entity.path,
            createdAt: DateTime.fromMicrosecondsSinceEpoch(
              int.parse(match.group(1)!),
              isUtc: true,
            ),
            reason: reason,
          ),
        );
      }
      snapshots.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return snapshots;
    });
  }

  Future<Uint8List> read(String filePath, {required String ownerId}) async {
    final directory = await _ownerDirectory(ownerId);
    return _guard('read', () async {
      if (!path.isWithin(directory.path, filePath)) {
        throw ArgumentError('Not a snapshot of this account');
      }
      return File(filePath).readAsBytes();
    });
  }

  Future<void> delete(String filePath, {required String ownerId}) async {
    final directory = await _ownerDirectory(ownerId);
    return _guard('delete', () async {
      if (!path.isWithin(directory.path, filePath)) return;
      final file = File(filePath);
      if (await file.exists()) await file.delete();
    });
  }

  Future<void> deleteAll({required String ownerId}) async {
    final directory = await _ownerDirectory(ownerId);
    return _guard('deleteAll', () async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
  }

  Future<void> _prune(String ownerId) async {
    final all = await list(ownerId: ownerId);
    // The newest copy from before a Replace import stays even when later
    // deletes would push it out: it is the one that undoes the biggest change.
    final pinned = all
        .where((s) => s.reason == SafetySnapshotReason.replaceImport)
        .firstOrNull;
    for (final old in all.skip(keep)) {
      if (old.path == pinned?.path) continue;
      await delete(old.path, ownerId: ownerId);
    }
  }
}
