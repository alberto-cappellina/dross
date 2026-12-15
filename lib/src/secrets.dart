import 'adb.dart';
import 'scanner.dart';

/// One secret-looking value found in a text file. [preview] is already masked: the full value is never kept.
class SecretHit {
  SecretHit(this.path, this.type, this.severity, this.preview);
  final String path;
  final String type;
  final int severity; // 0 low, 1 medium, 2 high
  final String preview;
}

// type, severity, regex (ERE, so the phone's grep and Dart read it the same way). Order matters: the first match wins.
const _generic = r'''([Pp]ass([Ww]or)?d|[Ss]ecret|[Aa][Pp][Ii][_-]?[Kk]ey|[Tt]oken)["']?[ ]*[:=][ ]*["'][^"' ]{8,}["']''';
const _types = <(String, int, String)>[
  ('Private key', 2, r'-----BEGIN [A-Z ]*PRIVATE KEY'),
  ('AWS access key', 2, r'AKIA[0-9A-Z]{16}'),
  ('GitHub token', 2, r'gh[pousr]_[A-Za-z0-9]{36,}'),
  ('Stripe live key', 2, r'sk_live_[0-9a-zA-Z]{24,}'),
  ('SendGrid key', 2, r'SG\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{43}'),
  ('Secret key (sk-...)', 2, r'sk-[A-Za-z0-9_-]{32,}'),
  ('Slack token', 1, r'xox[baprs]-[A-Za-z0-9-]{10,}'),
  ('Google API key', 1, r'AIza[0-9A-Za-z_-]{35}'),
  ('Telegram bot token', 1, r'[0-9]{8,10}:AA[A-Za-z0-9_-]{33}'),
  ('JWT', 1, r'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'),
  ('Password / token assignment', 0, _generic),
];

final _all = _types.map((t) => t.$3).join('|');
final _compiled = [for (final t in _types) (t.$1, t.$2, RegExp(t.$3))];

const _exts = [
  'txt', 'csv', 'json', 'xml', 'log', 'env', 'properties', 'yml', 'yaml', 'ini', 'conf', 'cfg', 'md', 'toml',
  'pem', 'key', 'ovpn', 'sh', 'js', 'html',
];
const _maxFileKb = 2048;

String _q(String s) => "'${s.replaceAll("'", "'\\''")}'";
String get _names => _exts.map((e) => "-name '*.$e'").join(' -o ');

/// Folders searched one by one (so progress can be shown): every top-level folder, plus each app folder
/// under Android/{data,media,obb}; loose files in the storage root are a unit of their own.
Future<List<String>> secretUnits() async {
  final out = await Adb.shell(
      "find $storageRoot -maxdepth 1 -mindepth 1 -type d 2>/dev/null; "
      "find $storageRoot/Android/data $storageRoot/Android/media $storageRoot/Android/obb -maxdepth 1 -mindepth 1 -type d 2>/dev/null");
  final dirs = out.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty && l != '$storageRoot/Android').toList();
  if (dirs.isEmpty) throw 'no folders found, is the phone connected and authorised?'; // adb answers empty when the phone is gone
  return [...dirs, storageRoot]; // the root itself is searched shallowly, see below
}

/// How many files would be searched, and how many bytes: the basis of the time estimate.
Future<({int files, int bytes})> secretPlan() async {
  final out = await Adb.shell("find $storageRoot -type f \\( $_names \\) -size -${_maxFileKb}k -exec stat -c '%s' {} + 2>/dev/null");
  final sizes = out.split('\n').map((l) => int.tryParse(l.trim())).whereType<int>();
  return (files: sizes.length, bytes: sizes.fold(0, (a, b) => a + b));
}

// shortcut: only text-like files under 2 MB are searched, on the phone itself (nothing is downloaded);
// PDFs, DOCX, databases and other binaries are not looked into.
Future<List<SecretHit>> searchUnit(String dir) async {
  final shallow = dir == storageRoot ? '-maxdepth 1' : '';
  final out = await Adb.shell(
      "find ${_q(dir)} $shallow -type f \\( $_names \\) -size -${_maxFileKb}k -exec grep -IEoH -e ${_q(_all)} {} + 2>/dev/null | head -n 400");
  return parseHits(out);
}

List<SecretHit> parseHits(String out) {
  final seen = <String>{};
  final hits = <SecretHit>[];
  for (final line in out.split('\n')) {
    final m = RegExp('^($storageRoot/[^:]*):(.+)\$').firstMatch(line.trim());
    if (m == null) continue;
    final path = m.group(1)!, found = m.group(2)!;
    for (final (name, severity, rx) in _compiled) {
      if (!rx.hasMatch(found)) continue;
      final hit = SecretHit(path, name, severity, mask(name, found));
      if (seen.add('$path|$name|${hit.preview}')) hits.add(hit);
      break;
    }
  }
  hits.sort((a, b) => b.severity.compareTo(a.severity));
  return hits;
}

/// Shows enough to recognise a value, never all of it: first 4 and last 2 characters.
String mask(String type, String found) {
  String m(String v) => v.length <= 8 ? '****' : '${v.substring(0, 4)}…${v.substring(v.length - 2)} (${v.length} chars)';
  if (type == 'Private key') return found; // only the harmless header line was matched
  final a = RegExp(r'''^(\w+)["']?\s*[:=]\s*["'](.+)["']$''').firstMatch(found);
  if (type == 'Password / token assignment' && a != null) return '${a.group(1)}: ${m(a.group(2)!)}';
  return m(found);
}

String appLabel(String path) => groupKey(path).$1;
