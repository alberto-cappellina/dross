import 'dart:io';

import 'adb.dart';
import 'scanner.dart';

/// `~/Downloads/Dross/<prefix><timestamp>`: a new folder per download, so nothing is ever overwritten.
String newDownloadDir([String prefix = '']) {
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'] ?? '.';
  final t = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
  return '$home${Platform.pathSeparator}Downloads${Platform.pathSeparator}Dross${Platform.pathSeparator}$prefix$t';
}

/// The phone path relative to the storage root, so the folder structure is kept; null if it is not safe.
String? relativeTarget(String remote) {
  if (!remote.startsWith('$storageRoot/')) return null;
  final parts = remote.substring(storageRoot.length + 1).split('/');
  if (parts.any((p) => p.isEmpty || p == '..')) return null;
  return parts.join(Platform.pathSeparator);
}

// shortcut: names that are invalid on Windows (e.g. a ':') are not rewritten, such a file just fails.
Future<bool> download(String remote, String destDir) async {
  final rel = relativeTarget(remote);
  if (rel == null) return false;
  final local = '$destDir${Platform.pathSeparator}$rel';
  await Directory(File(local).parent.path).create(recursive: true);
  final r = await Process.run(Adb.locate(), ['pull', remote, local]);
  return r.exitCode == 0 && File(local).existsSync();
}

void openFolder(String dir) {
  final cmd = Platform.isMacOS ? 'open' : Platform.isWindows ? 'explorer' : 'xdg-open';
  Process.run(cmd, [dir]);
}
