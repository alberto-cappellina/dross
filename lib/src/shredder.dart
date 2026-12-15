import 'adb.dart';
import 'scanner.dart';

/// One random pass over the file's own blocks, sync, delete. Best effort on flash storage (see README).
Future<bool> shred(String path) async {
  // Only the shared storage, and no quotes/newlines: the path is embedded in a single-quoted shell string.
  if (!path.startsWith('$storageRoot/') || path.contains("'") || path.contains('\n')) return false;
  final script = '''
f='$path'; [ -f "\$f" ] && sz=\$(stat -c %s "\$f") && \\
{ [ "\$sz" -eq 0 ] || dd if=/dev/urandom of="\$f" bs=\$sz count=1 conv=notrunc 2>/dev/null; } && \\
sync && rm -f "\$f" && [ ! -e "\$f" ] && echo SHREDDED
am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://\$f" >/dev/null 2>&1
''';
  try {
    return (await Adb.shell(script)).contains('SHREDDED');
  } catch (_) {
    return false;
  }
}
