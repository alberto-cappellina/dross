import 'adb.dart';
import 'scanner.dart';

String _q(String s) => "'${s.replaceAll("'", "'\\''")}'";

/// Puts a trashed file back in its folder under its original name, on the phone. Never overwrites: if the name is
/// taken, " (restored)" goes before the extension. Returns the new path, or null if nothing was changed.
// shortcut: the file is only renamed; Android's media database still lists it as trashed until the next media scan
// (a scan of the file is requested, best effort). Upgrade: update MediaStore (IS_TRASHED) through `content update`.
Future<String?> restoreFile(String path) async {
  var to = restoreTarget(path);
  if (to == null) return null;
  if ((await Adb.shell('[ -e ${_q(to)} ] && echo taken')).trim() == 'taken') {
    final dot = to.lastIndexOf('.');
    to = dot > to.lastIndexOf('/') ? '${to.substring(0, dot)} (restored)${to.substring(dot)}' : '$to (restored)';
  }
  final out = await Adb.shell('mv -n ${_q(path)} ${_q(to)} && [ -e ${_q(to)} ] && [ ! -e ${_q(path)} ] && echo ok');
  if (out.trim() != 'ok') return null;
  await Adb.shell('am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d ${_q('file://$to')} >/dev/null 2>&1');
  return to;
}
