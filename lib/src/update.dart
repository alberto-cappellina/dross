import 'dart:convert';
import 'dart:io';

/// Keep equal to `version:` in pubspec.yaml (a test checks it).
const appVersion = '0.0.2';

/// GitHub "owner/repo" that hosts the releases. Empty = the update check is off.
const updateRepo = 'alberto-cappellina/dross';

/// A newer release: its version and the page to download it from.
typedef Update = ({String version, String url});

/// True when [a] is a higher version than [b]. Numeric, dot-separated ("0.1.10" > "0.1.9"); a leading "v" is ignored.
bool isNewer(String a, String b) {
  List<int> parts(String v) => v.replaceFirst(RegExp('^v'), '').split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  return false;
}

/// Reads GitHub's "latest release" answer; null if it is not a newer release of ours.
Update? parseLatest(String body, {String current = appVersion}) {
  final j = jsonDecode(body);
  if (j is! Map || j['tag_name'] is! String || j['html_url'] is! String) return null;
  final url = j['html_url'] as String;
  if (!url.startsWith('https://github.com/')) return null; // only ever open GitHub pages
  final v = (j['tag_name'] as String).replaceFirst(RegExp('^v'), '');
  return isNewer(v, current) ? (version: v, url: url) : null;
}

/// Asks GitHub for the latest release. Any failure (offline, no release yet, rate limit) means "no update": it must never bother the user.
/// Only the request itself leaves the computer: no phone data, no identifiers.
Future<Update?> checkForUpdate() async {
  if (updateRepo.isEmpty) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final req = await client.getUrl(Uri.parse('https://api.github.com/repos/$updateRepo/releases/latest'));
    req.headers.set('Accept', 'application/vnd.github+json');
    req.headers.set('User-Agent', 'Dross');
    final res = await req.close().timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    return parseLatest(await res.transform(utf8.decoder).join());
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
