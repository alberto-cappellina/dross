import 'package:flutter/foundation.dart';

import 'adb.dart';
import 'audit.dart';
import 'diskstats.dart';
import 'download.dart';
import 'duplicates.dart';
import 'thumbnails.dart';
import 'scanner.dart';
import 'recover.dart';
import 'secrets.dart';
import 'shredder.dart';

enum Section { files, recover, audit, duplicates, secrets }

class AppModel extends ChangeNotifier {
  List<ImageGroup> groups = [];
  Set<String> selected = {};
  Map<String, AppUsage> usage = {};
  String status = 'Looking for a device...';
  String device = '';
  bool offline = false; // no usable phone (none, unauthorized, several, no adb): the UI shows the knocked-out sieve
  String? sidebar;
  bool busy = false;
  bool onlyExif = false; // grid shows only images that carry EXIF data
  void setOnlyExif(bool v) {
    onlyExif = v;
    notifyListeners();
  }

  FileKind category = FileKind.image;
  void setCategory(FileKind k) {
    category = k;
    notifyListeners();
  }

  // Secrets: found values (masked) in text files, searched on the phone itself.
  List<SecretHit>? secrets; // null until a search has run
  bool secretsRunning = false;
  bool _secretsCancel = false;
  int secretsDone = 0, secretsTotal = 0;
  String secretsCurrent = '';

  void cancelSecrets() => _secretsCancel = true;

  Future<void> findSecrets() async {
    secretsRunning = true;
    _secretsCancel = false;
    secretsDone = 0;
    secretsTotal = 0;
    notifyListeners();
    final found = <SecretHit>[];
    try {
      final units = await secretUnits();
      secretsTotal = units.length;
      for (var i = 0; i < units.length && !_secretsCancel; i++) {
        secretsDone = i;
        secretsCurrent = units[i];
        notifyListeners();
        found.addAll(await searchUnit(units[i]));
      }
      secretsDone = secretsTotal;
      // Sizes of the files with a finding, so they can be selected, downloaded and shredded like any other.
      final paths = found.map((h) => h.path).toSet().where((p) => !allPaths.contains(p)).toList();
      for (var i = 0; i < paths.length; i += 40) {
        final chunk = paths.skip(i).take(40).map((p) => "'${p.replaceAll("'", "'\\''")}'").join(' ');
        for (final l in (await Adb.shell("stat -c '%s %n' $chunk 2>/dev/null")).split('\n')) {
          final sp = l.indexOf(' ');
          final n = sp < 0 ? null : int.tryParse(l.substring(0, sp));
          if (n != null) extraSizes[l.substring(sp + 1).trim()] = n;
        }
      }
      found.sort((a, b) => b.severity.compareTo(a.severity));
      secrets = found;
      status = 'Secrets: ${found.length} findings in ${found.map((h) => h.path).toSet().length} files';
    } catch (e) {
      status = 'Secrets search failed: $e';
      if (found.isNotEmpty) secrets ??= found; // no results at all: back to the start screen, not a false "none found"
    }
    secretsRunning = false;
    notifyListeners();
  }

  int maxChars = 20000; // text viewer limit, set in the preferences
  void setMaxChars(int n) {
    maxChars = n;
    notifyListeners();
  }

  Section section = Section.files;
  bool get auditView => section == Section.audit;
  bool auditing = false;
  int auditDone = 0, auditTotal = 0;
  String auditCurrent = '';
  AuditResult? audit;
  String? auditError;

  void showSection(Section s) {
    section = s;
    if (groups.isNotEmpty) status = ''; // keep it when it is the only message on screen (no device, no scan)
    notifyListeners();
    if (s == Section.audit && audit == null) loadAudit();
  }

  // Duplicates: perceptual hashes are kept for the session, keyed by path and size.
  final _hashes = <String, int>{};
  final dupSizes = <String, int>{};
  bool dupRunning = false;
  bool _dupCancel = false;
  int dupDone = 0, dupTotal = 0;
  List<List<String>>? duplicates; // null until a search has run; riskiest (most apps) first

  void cancelDuplicates() => _dupCancel = true;

  // shortcut: every candidate is transferred whole to be hashed; upgrade to device-side thumbnails if slow.
  List<String> _dupCandidates() {
    final todo = <String>[];
    dupSizes.clear();
    for (final g in groups) {
      for (final p in g.paths) {
        final size = g.sizes[p] ?? 0;
        if (kindOf(p) == FileKind.image && size >= 5000 && size <= 8 * 1024 * 1024) {
          todo.add(p);
          dupSizes[p] = size;
        }
      }
    }
    return todo;
  }

  /// What a search would cost right now: images to compare, those still to download, their size, and a time guess.
  // shortcut: the estimate is calibrated on one phone (about 0.05 s per file + 30 MB/s, 937 images took 62 s);
  // upgrade to a running average measured during the search.
  ({int total, int fresh, int bytes, Duration eta}) duplicatePlan() {
    final todo = _dupCandidates();
    final fresh = todo.where((p) => !_hashes.containsKey('$p|${dupSizes[p]}')).toList();
    final bytes = fresh.fold(0, (a, p) => a + dupSizes[p]!);
    return (total: todo.length, fresh: fresh.length, bytes: bytes, eta: Duration(seconds: (fresh.length * 0.05 + bytes / 30e6).ceil()));
  }

  Future<void> findDuplicates() async {
    final todo = _dupCandidates();
    dupRunning = true;
    _dupCancel = false;
    dupDone = 0;
    dupTotal = todo.length;
    notifyListeners();
    final net = Limiter(4), decode = Limiter(2);
    await Future.wait(todo.map((p) async {
      final key = '$p|${dupSizes[p]}';
      if (!_hashes.containsKey(key) && !_dupCancel) {
        final data = await net.run(() async {
          if (_dupCancel) return Uint8List(0);
          try {
            return await Adb.read(p);
          } catch (_) {
            return Uint8List(0);
          }
        });
        if (data.isNotEmpty) {
          final h = await decode.run(() => perceptualHash(data));
          if (h != null) _hashes[key] = h;
        }
      }
      if (++dupDone % 5 == 0) notifyListeners();
    }));
    final hashes = {for (final p in todo) if (_hashes['$p|${dupSizes[p]}'] != null) p: _hashes['$p|${dupSizes[p]}']!};
    duplicates = clusterHashes(hashes)
      ..sort((a, b) {
        final byApps = _apps(b).compareTo(_apps(a));
        return byApps != 0 ? byApps : b.length.compareTo(a.length);
      });
    dupRunning = false;
    status = 'Duplicates: ${duplicates!.length} groups among ${hashes.length} images';
    notifyListeners();
  }

  int _apps(List<String> g) => g.map((p) => groupKey(p).$1).toSet().length;

  Future<void> loadAudit() async {
    auditing = true;
    auditError = null;
    auditDone = 0;
    auditTotal = 0;
    notifyListeners();
    try {
      audit = await runAudit(onProgress: (d, t, p) {
        auditDone = d;
        auditTotal = t;
        auditCurrent = p;
        notifyListeners();
      });
    } catch (e) {
      auditError = 'Audit failed: $e';
    }
    auditing = false;
    notifyListeners();
  }

  bool showLeftovers = false; // the Leftovers tab instead of the originals
  void setShowLeftovers(bool v) {
    showLeftovers = v;
    notifyListeners();
  }

  bool scanning = false; // true only while the phone is being scanned

  // Files found by the secrets search that are not in the file groups (json, xml, log...): still downloadable and shreddable.
  final extraSizes = <String, int>{};
  Iterable<String> get allPaths => [...groups.expand((g) => g.paths), ...extraSizes.keys];
  ImageGroup? get current => groups.where((g) => g.id == sidebar).firstOrNull;
  int bytesOf(Set<String> paths) =>
      groups.fold(0, (a, g) => a + g.sizes.entries.where((e) => paths.contains(e.key)).fold(0, (b, e) => b + e.value)) +
      extraSizes.entries.where((e) => paths.contains(e.key)).fold(0, (b, e) => b + e.value);
  int get selectedBytes => bytesOf(selected);

  void _set(void Function() change) {
    change();
    notifyListeners();
  }

  Future<void> refresh() async {
    _set(() => busy = true);
    try {
      switch (await Adb.deviceState()) {
        case 'device':
          offline = false;
          device = await Adb.deviceName();
          _set(() {
            scanning = true;
            status = 'Scanning $device...';
          });
          groups = await scan();
          duplicates = null;
          secrets = null;
          extraSizes.clear();
          usage = await loadUsage();
          selected = selected.intersection(allPaths.toSet());
          _ensureOpen();
          status = '$device: ${allPaths.length} files, ${formatBytes(groups.fold(0, (a, g) => a + g.bytes))} in ${groups.length} groups';
        case 'unauthorized':
          _clear('Device unauthorized: confirm the USB debugging prompt on the phone.');
        case 'multiple':
          _clear('Several devices connected: leave only one plugged in.');
        default:
          _clear('No device connected.');
      }
    } on AdbNotFound catch (e) {
      _clear(e.toString());
    } finally {
      busy = false;
      scanning = false;
      notifyListeners();
    }
  }

  /// Keeps a group open so the grid is never empty while images exist.
  void _ensureOpen() {
    if (current == null) sidebar = groups.isEmpty ? null : groups.first.id;
  }

  void _clear(String message) {
    groups = [];
    selected = {};
    sidebar = null;
    offline = true;
    status = message;
  }

  void select(Iterable<String> paths) => _set(() => selected = {...selected, ...paths});
  void clearSelection() => _set(() => selected = {});
  void open(String id) => _set(() => sidebar = id);
  void toggle(String path) => _set(() => selected.contains(path) ? selected.remove(path) : selected.add(path));

  /// Copies the selected files to a new folder on this computer and returns it (null if nothing was copied).
  Future<String?> downloadSelected() async {
    _set(() => busy = true);
    final todo = allPaths.where(selected.contains).toList();
    final dir = newDownloadDir();
    var ok = 0;
    for (var i = 0; i < todo.length; i++) {
      _set(() => status = 'Downloading ${i + 1}/${todo.length}...');
      if (await download(todo[i], dir)) ok++;
    }
    status = 'Downloaded $ok of ${todo.length} to $dir';
    busy = false;
    notifyListeners();
    return ok > 0 ? dir : null;
  }

  // Recover: leftovers that still hold something (trash = the original file, thumbnail = a reduced copy).
  // Its own selection, so nothing picked here can be shredded by mistake from the File section.
  Set<String> recoverSel = {};
  List<({String path, String group, bool app, Leftover kind, int size})> get recoverables => [
        for (final g in groups)
          for (final p in g.paths)
            if (leftoverKind(p) case final k? when k != Leftover.appCache) (path: p, group: g.id, app: g.isApp, kind: k, size: g.sizes[p] ?? 0),
      ];
  int get recoverBytes => recoverables.where((r) => recoverSel.contains(r.path)).fold(0, (a, r) => a + r.size);
  bool get canRestore => recoverSel.isNotEmpty && recoverSel.every((p) => restoreTarget(p) != null);
  void toggleRecover(String path) => _set(() => recoverSel.contains(path) ? recoverSel.remove(path) : recoverSel.add(path));
  void setRecover(Iterable<String> paths) => _set(() => recoverSel = {...paths});

  /// Copies the picked files to a new `recovered-<time>` folder on this computer; returns it (null if nothing was copied).
  Future<String?> recoverToComputer() async {
    _set(() => busy = true);
    final todo = recoverSel.toList();
    final dir = newDownloadDir('recovered-');
    var ok = 0;
    for (var i = 0; i < todo.length; i++) {
      _set(() => status = 'Recovering ${i + 1}/${todo.length}...');
      if (await download(todo[i], dir)) ok++;
    }
    status = 'Recovered $ok of ${todo.length} to $dir';
    busy = false;
    notifyListeners();
    return ok > 0 ? dir : null;
  }

  /// Puts the picked trash files back where they were, on the phone, then rescans. Returns how many were restored.
  Future<int> restoreOnPhone() async {
    _set(() => busy = true);
    final todo = recoverSel.toList();
    var ok = 0;
    for (var i = 0; i < todo.length; i++) {
      _set(() => status = 'Restoring ${i + 1}/${todo.length}...');
      if (await restoreFile(todo[i]) != null) ok++;
    }
    recoverSel = {};
    busy = false;
    await refresh();
    status = 'Restored $ok of ${todo.length} on $device';
    notifyListeners();
    return ok;
  }

  Future<void> shredSelected() async {
    _set(() => busy = true);
    final todo = allPaths.where(selected.contains).toList();
    final done = <String>{};
    for (var i = 0; i < todo.length; i++) {
      _set(() => status = 'Shredding ${i + 1}/${todo.length}...');
      if (await shred(todo[i])) done.add(todo[i]);
    }
    final freed = bytesOf(done);
    for (final g in groups) {
      g.paths.removeWhere(done.contains);
      g.sizes.removeWhere((p, _) => done.contains(p));
    }
    groups.removeWhere((g) => g.paths.isEmpty);
    extraSizes.removeWhere((p, _) => done.contains(p));
    secrets = secrets?.where((h) => !done.contains(h.path)).toList();
    duplicates = duplicates?.map((c) => c.where((p) => !done.contains(p)).toList()).where((c) => c.length > 1).toList();
    _ensureOpen();
    selected = selected.difference(done);
    final failed = todo.length - done.length;
    status = 'Shredded ${done.length} (${formatBytes(freed)} freed)${failed > 0 ? ', $failed failed (still selected)' : ''}';
    busy = false;
    notifyListeners();
  }
}
