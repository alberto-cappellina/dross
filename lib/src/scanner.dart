import 'adb.dart';

const storageRoot = '/storage/emulated/0';

class ImageGroup {
  ImageGroup(this.id, this.isApp);
  final String id; // package name for apps, top folder otherwise
  final bool isApp;
  final List<String> paths = [];
  final Map<String, int> sizes = {};
  int get bytes => sizes.values.fold(0, (a, b) => a + b);
}

enum FileKind {
  image('Images'),
  document('Documents'),
  video('Video'),
  audio('Audio'),
  risky('Risky');

  const FileKind(this.label);
  final String label;
}

// Extensions (find -iname patterns) per kind. Risky wins over the others (an .apk is risky, not a document).
const _imageExt = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic', 'heif'];
const _documentExt = ['pdf', 'doc', 'docx', 'txt', 'csv', 'xls', 'xlsx'];
const _videoExt = ['mp4', 'mkv', 'mov', '3gp', 'avi', 'webm'];
const _audioExt = ['mp3', 'm4a', 'aac', 'wav', 'ogg', 'opus', 'amr', 'flac'];
const _highRiskExt = ['pem', 'key', 'kdbx', 'kdb', 'hprof', 'p12', 'pfx', 'jks', 'keystore', 'crypt*'];
const _mediumRiskExt = ['apk'];

// By extension everywhere, plus magic bytes in the MIUI Gallery cache (its files have no extension).
final _scanScript = """
find /storage/emulated/0 -type f \\( ${[..._imageExt, ..._documentExt, ..._videoExt, ..._audioExt, ..._highRiskExt, ..._mediumRiskExt].map((e) => "-iname '*.$e'").join(' -o ')} \\) -exec stat -c '%s %n' {} + 2>/dev/null
for f in /storage/emulated/0/Android/data/com.miui.gallery/files/gallery_disk_cache/*/*.0; do
  [ -f "\$f" ] || continue
  case \$(head -c 3 "\$f" | od -An -tx1 | tr -d ' ') in ffd8ff|89504e) stat -c '%s %n' "\$f";; esac
done
""";

Future<List<ImageGroup>> scan() async => parseScan(await Adb.shell(_scanScript));

/// Lines are `size path`.
List<ImageGroup> parseScan(String out) {
  final groups = <String, ImageGroup>{};
  for (final line in out.split('\n')) {
    final space = line.indexOf(' ');
    if (space < 0) continue;
    final size = int.tryParse(line.substring(0, space));
    final path = line.substring(space + 1).trim();
    if (size == null || !path.startsWith('$storageRoot/')) continue;
    final (key, isApp) = groupKey(path);
    final g = groups.putIfAbsent(key, () => ImageGroup(key, isApp));
    g.paths.add(path);
    g.sizes[path] = size;
  }
  return groups.values.toList()..sort((a, b) => b.paths.length.compareTo(a.paths.length));
}

/// Android/{data,media,obb}/`package`/... belongs to that app; anything else to its top folder.
(String, bool) groupKey(String path) {
  final c = path.substring(storageRoot.length + 1).split('/');
  if (c.length >= 3 && c[0] == 'Android' && const ['data', 'media', 'obb'].contains(c[1])) return (c[2], true);
  return (c.length > 1 ? c[0] : '(storage root)', false);
}

/// Where a file sits says what it probably is. Only the trash is certain; thumbnail caches and app caches
/// also hold copies of photos that still exist, so they are "possible" leftovers of deleted files.
enum Leftover {
  trash('Trash', 'certain'),
  thumbnail('Thumbnail', 'probable'),
  appCache('App cache', 'to verify');

  const Leftover(this.label, this.certainty);
  final String label;
  final String certainty;
  String get text => '$label · $certainty';
}

// shortcut: classification by location only (no check that the original is really gone); upgrade with a
// MediaStore lookup where file names carry an id, or a visual comparison for hashed caches.
Leftover? leftoverKind(String path) {
  final rel = path.startsWith('$storageRoot/') ? path.substring(storageRoot.length + 1) : path;
  final c = rel.split('/');
  final name = c.last;
  if (name.startsWith('.trashed-') || name.startsWith('.pending-')) return Leftover.trash;
  const trash = {'.trash-storage', '.globalTrash', '.Trash', '.trash', 'recently_deleted'};
  if (c.any(trash.contains)) return Leftover.trash;
  const thumbs = {'.thumbnails', '.thumbcache', 'gallery_disk_cache'};
  if (c.any(thumbs.contains)) return Leftover.thumbnail;
  if (c.length > 3 && c[0] == 'Android' && c[1] == 'data' && c[3] == 'cache') return Leftover.appCache;
  if (c.contains('.Statuses') || c.contains('.Thumbs')) return Leftover.appCache; // WhatsApp
  return null;
}

/// `.trashed-<expiry>-<name>` (Android's trash) goes back to `<name>` in the same folder; null for anything else.
String? restoreTarget(String path) {
  if (!path.startsWith('$storageRoot/')) return null;
  final i = path.lastIndexOf('/');
  final m = RegExp(r'^\.trashed-\d+-(.+)$').firstMatch(path.substring(i + 1));
  return m == null ? null : '${path.substring(0, i + 1)}${m.group(1)}';
}

String _ext(String path) {
  final name = path.split('/').last;
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

/// Unknown extensions count as images: the only extensionless-looking files scanned are the Gallery cache ones.
FileKind kindOf(String path) {
  final e = _ext(path);
  if (riskOf(path) != null) return FileKind.risky;
  if (_documentExt.contains(e)) return FileKind.document;
  if (_videoExt.contains(e)) return FileKind.video;
  if (_audioExt.contains(e)) return FileKind.audio;
  return FileKind.image;
}

/// High: keys, key stores, encrypted chat backups, memory dumps. Medium: installable packages.
String? riskOf(String path) {
  final e = _ext(path);
  if (_highRiskExt.contains(e) || e.startsWith('crypt')) return 'High risk';
  if (_mediumRiskExt.contains(e)) return 'Medium risk';
  return null;
}
