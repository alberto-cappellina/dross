import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class AdbNotFound implements Exception {
  @override
  String toString() => 'adb not found. Install platform-tools or set the ADB environment variable.';
}

/// Thin wrapper over the adb binary. Everything the app does on the phone goes through here.
class Adb {
  static String? _path;

  /// GUI apps do not inherit the shell PATH, so the usual install folders are tried too.
  static String locate() {
    if (_path != null) return _path!;
    final env = Platform.environment;
    if (env['ADB'] != null) return _path = env['ADB']!;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
    final exe = Platform.isWindows ? 'adb.exe' : 'adb';
    final dirs = <String>[
      ...(env['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'),
      '/opt/homebrew/bin',
      '/usr/local/bin',
      '$home/Library/Android/sdk/platform-tools',
      '$home/Android/Sdk/platform-tools',
      '$home/android/platform-tools',
      if (env['LOCALAPPDATA'] != null) '${env['LOCALAPPDATA']}\\Android\\Sdk\\platform-tools',
    ];
    for (final d in dirs) {
      if (d.isEmpty) continue;
      final f = File('$d${Platform.pathSeparator}$exe');
      if (f.existsSync()) return _path = f.path;
    }
    throw AdbNotFound();
  }

  static Future<Uint8List> run(List<String> args) async {
    final r = await Process.run(locate(), args, stdoutEncoding: null, stderrEncoding: null);
    return Uint8List.fromList(r.stdout as List<int>);
  }

  static Future<String> shell(String script) async =>
      utf8.decode(await run(['shell', script]), allowMalformed: true).replaceAll('\r', '');

  /// "device", "unauthorized", "multiple", or null when nothing is connected.
  static Future<String?> deviceState() async {
    final out = utf8.decode(await run(['devices']), allowMalformed: true);
    final states = out
        .split('\n')
        .where((l) => l.contains('\t'))
        .map((l) => l.split('\t').last.trim())
        .toList();
    if (states.length > 1) return 'multiple';
    return states.isEmpty ? null : states.first;
  }

  /// e.g. "Google Pixel 7 (2A08...)", shown so you always know which phone you are about to modify.
  static Future<String> deviceName() async {
    final out = await shell('getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.serialno');
    final l = out.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    return l.length == 3 ? '${l[0]} ${l[1]} (${l[2]})' : 'unknown device';
  }

  static Future<Uint8List> read(String remotePath) =>
      run(['exec-out', "cat '${remotePath.replaceAll("'", "'\\''")}'"]);

  /// First [bytes] bytes only, so a huge file is never transferred whole just to be glanced at.
  static Future<Uint8List> readHead(String remotePath, int bytes) =>
      run(['exec-out', "head -c $bytes '${remotePath.replaceAll("'", "'\\''")}'"]);
}
