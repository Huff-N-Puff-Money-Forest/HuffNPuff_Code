import 'dart:async';
import 'dart:io';

final Map<String, Future<void>> _isolateQueues = <String, Future<void>>{};

/// Serializes build/config mutations across isolates and processes via file lock.
Future<T> runWithHnpLock<T>(
  Directory projectRoot,
  Future<T> Function() action,
) async {
  final canonicalKey = projectRoot.resolveSymbolicLinksSync();
  final gate = Completer<void>();
  final prior = _isolateQueues[canonicalKey];
  _isolateQueues[canonicalKey] = gate.future;
  final lockFile = File.fromUri(
    projectRoot.absolute.uri.resolve('build/.hnp_build.lock'),
  );
  try {
    if (prior != null) await prior;
    await lockFile.parent.create(recursive: true);
    final raf = await lockFile.open(mode: FileMode.append);
    try {
      await raf.lock(FileLock.blockingExclusive);
      return await action();
    } finally {
      await raf.close();
    }
  } finally {
    if (identical(_isolateQueues[canonicalKey], gate.future)) {
      _isolateQueues.remove(canonicalKey);
    }
    gate.complete();
  }
}

/// Atomically replaces a batch of files with automatic rollback on failure.
void commitAtomicFileSet(Map<File, List<int>> pendingWrites) {
  final batch = <({File dest, Directory sandbox, File staged, File? prev})>[];
  var applied = 0;
  final preserveOnError = <Directory>{};
  try {
    for (final item in pendingWrites.entries) {
      final dest = item.key;
      final existed = dest.existsSync();
      if (existed && _bytesEqual(dest.readAsBytesSync(), item.value)) {
        continue;
      }
      dest.parent.createSync(recursive: true);
      final sandbox = dest.parent.createTempSync('.hnp-stage-');
      final staged = File.fromUri(sandbox.uri.resolve('staged'));
      final prev = existed ? File.fromUri(sandbox.uri.resolve('backup')) : null;
      batch.add((dest: dest, sandbox: sandbox, staged: staged, prev: prev));
      if (prev != null) {
        dest.copySync(prev.path);
        dest.copySync(staged.path);
      }
      staged.writeAsBytesSync(item.value, flush: true);
    }
    for (final entry in batch) {
      entry.staged.renameSync(entry.dest.path);
      applied++;
    }
  } catch (_) {
    for (final entry in batch.take(applied).toList().reversed) {
      try {
        if (entry.prev case final backup?) {
          backup.renameSync(entry.dest.path);
        } else {
          entry.dest.deleteSync();
        }
      } on FileSystemException {
        preserveOnError.add(entry.sandbox);
        stderr.writeln(
          'Rollback failed for ${entry.dest.path}; recovery kept in ${entry.sandbox.path}',
        );
      }
    }
    rethrow;
  } finally {
    for (final entry in batch) {
      if (preserveOnError.contains(entry.sandbox)) continue;
      try {
        entry.sandbox.deleteSync(recursive: true);
      } on FileSystemException {
        stderr.writeln('Could not remove staging dir ${entry.sandbox.path}');
      }
    }
  }
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
