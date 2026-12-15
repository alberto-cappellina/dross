// A fictional phone for screenshots: made-up apps, pictures from tool/demo/, nothing from a real device.
//
//   python3 tool/make_demo.py      (once: draws the pictures)
//   flutter build macos -t tool/demo.dart
//   open --env DEMO_DIR=$PWD/tool/demo [--env DEMO_SCENE=scanning|offline] build/macos/Build/Products/Release/Dross.app
//
// Rebuild without `-t` afterwards to get the real app back.
import 'dart:io';

import 'package:dross/main.dart';
import 'package:dross/src/audit.dart';
import 'package:dross/src/diskstats.dart';
import 'package:dross/src/model.dart';
import 'package:dross/src/scanner.dart';
import 'package:dross/src/secrets.dart';
import 'package:dross/src/thumbnails.dart';
import 'package:flutter/material.dart';

final _dir = Platform.environment['DEMO_DIR'] ?? 'tool/demo';
final _scene = Platform.environment['DEMO_SCENE'] ?? 'files';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The number at the end of a file name picks the picture, so the same number in two apps is the same photo.
  Thumbnails.reader = (path) async {
    final n = int.tryParse(RegExp(r'(\d+)\.\w+$').firstMatch(path)?.group(1) ?? '') ?? 0;
    final f = File('$_dir/img_${(n % 16).toString().padLeft(2, '0')}.jpg');
    return f.existsSync() ? f.readAsBytes() : throw 'no demo picture';
  };
  runApp(DrossApp(model: _DemoModel(), checkUpdate: () async => null));
}

const _chat = 'net.chatterbox.messenger', _snap = 'io.snapview.app', _notes = 'app.pocketnotes.android';
const _fit = 'org.fitpal.tracker', _torch = 'dev.torchlite.app', _click = 'org.clickhelper.service';

class _DemoModel extends AppModel {
  static String _n(int n) => n.toString().padLeft(4, '0');

  ImageGroup _group(String id, bool app, Map<String, int> files) {
    final g = ImageGroup(id, app);
    files.forEach((p, size) {
      g.paths.add('$storageRoot/$p');
      g.sizes['$storageRoot/$p'] = size;
    });
    return g;
  }

  @override
  Future<void> refresh() async {
    device = 'Demo Phone (fictional)';
    if (_scene == 'scanning') {
      scanning = true;
      status = 'Scanning $device...';
      return notifyListeners();
    }
    if (_scene == 'offline') {
      offline = true;
      status = 'No device connected.';
      return notifyListeners();
    }
    const kb = 1024, mb = 1024 * 1024;
    final chat = 'Android/media/$_chat/Media/Images';
    final snap = 'Android/media/$_snap/Media';
    groups = [
      _group(_chat, true, {
        for (var i = 0; i < 12; i++) '$chat/CB-202603${10 + i}-${_n(i)}.jpg': (180 + i * 173) * kb,
        '$chat/.trashed-1767225600-CB-20260301-${_n(5)}.jpg': 910 * kb,
        '$chat/.trashed-1767225600-CB-20260301-${_n(9)}.jpg': 1400 * kb,
        'Android/media/$_chat/Media/Documents/invoice-march.pdf': 220 * kb,
        'Android/media/$_chat/Media/Documents/tickets.pdf': 390 * kb,
        'Android/media/$_chat/Media/Documents/contract-draft.docx': 48 * kb,
        'Android/data/$_chat/cache/img/${_n(2)}.jpg': 96 * kb,
        'Android/data/$_chat/cache/img/${_n(7)}.jpg': 88 * kb,
      }),
      _group(_snap, true, {
        for (var i = 0; i < 14; i++) '$snap/SV_${_n(i)}.jpg': (240 + i * 90) * kb,
        for (var i = 0; i < 4; i++) '$snap/clip_${_n(i)}.mp4': (3 + i * 5) * mb,
        for (var i = 3; i < 8; i++) 'Android/data/$_snap/files/.thumbnails/${_n(i)}.jpg': 14 * kb,
      }),
      _group('DCIM', false, {
        for (var i = 0; i < 10; i++) 'DCIM/Camera/IMG_202603${10 + i}_${_n(i)}.jpg': (1500 + i * 240) * kb,
        'DCIM/Camera/.trashed-1767225600-IMG_20260302_${_n(11)}.jpg': 2100 * kb,
        'DCIM/Camera/.trashed-1767225600-IMG_20260302_${_n(13)}.jpg': 1900 * kb,
      }),
      _group('Download', false, {
        'Download/bank-statement-feb.pdf': 310 * kb,
        'Download/notes-backup.txt': 4 * kb,
        'Download/server-config.json': 2 * kb,
        'Download/id_demo.pem': 2 * kb,
      }),
      _group(_notes, true, {
        'Android/media/$_notes/Notes/shopping.txt': 1 * kb,
        'Android/media/$_notes/Notes/plan.md': 6 * kb,
      }),
    ];
    usage = {for (final g in groups.where((g) => g.isApp)) g.id: AppUsage(34 * mb, g.bytes ~/ 2 + 6 * mb, 9 * mb)};
    sidebar = _chat;

    // Audit, duplicates and secrets are filled in, so the other sections can be shown right away.
    AppAudit a(String pkg, String installer, List<String> perms, [List<String> trackers = const []]) =>
        AppAudit(pkg, installer)..permissions.addAll(perms)..trackers.addAll(trackers);
    audit = AuditResult([
      a(_snap, 'null', ['CAMERA', 'READ_SMS', 'READ_MEDIA_IMAGES', 'ACCESS_FINE_LOCATION'], ['AppLovin', 'Google AdMob', 'Vungle']),
      a(_chat, 'com.android.vending', ['CAMERA', 'RECORD_AUDIO', 'READ_CONTACTS', 'ACCESS_FINE_LOCATION', 'READ_MEDIA_IMAGES'], ['Google Analytics', 'Facebook Audience Network']),
      a(_fit, 'com.android.vending', ['ACTIVITY_RECOGNITION', 'ACCESS_FINE_LOCATION', 'BODY_SENSORS'], ['Firebase Analytics']),
      a(_click, 'null', ['READ_CALL_LOG']),
      a(_torch, 'com.android.vending', ['CAMERA']),
      a(_notes, 'com.android.vending', []),
    ], [_click], []);
    duplicates = [
      ['$storageRoot/DCIM/Camera/IMG_20260311_${_n(1)}.jpg', '$storageRoot/$chat/CB-20260311-${_n(1)}.jpg', '$storageRoot/$snap/SV_${_n(1)}.jpg'],
      ['$storageRoot/DCIM/Camera/IMG_20260314_${_n(4)}.jpg', '$storageRoot/$chat/CB-20260314-${_n(4)}.jpg', '$storageRoot/$snap/SV_${_n(4)}.jpg'],
      ['$storageRoot/DCIM/Camera/IMG_20260318_${_n(8)}.jpg', '$storageRoot/$snap/SV_${_n(8)}.jpg'],
    ];
    dupSizes.addAll({for (final g in groups) ...g.sizes});
    final dl = '$storageRoot/Download';
    secrets = [
      SecretHit('$dl/id_demo.pem', 'Private key', 2, '-----BEGIN RSA PRIVATE KEY'),
      SecretHit('$dl/notes-backup.txt', 'AWS access key', 2, 'AKIA…QX (20 chars)'),
      SecretHit('$dl/server-config.json', 'Google API key', 1, 'AIza…9k (39 chars)'),
      SecretHit('$dl/server-config.json', 'Password / token assignment', 0, 'password: demo…42 (14 chars)'),
    ];
    extraSizes.addAll({for (final h in secrets!) h.path: 2 * 1024});
    status = '$device: ${allPaths.length} files in ${groups.length} groups';
    notifyListeners();
  }

  @override
  Future<void> loadAudit() async {} // already filled in
}
