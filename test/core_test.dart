import 'dart:io';
import 'dart:typed_data';

import 'package:dross/src/app_info.dart';
import 'package:dross/src/audit.dart';
import 'package:dross/src/download.dart';
import 'package:dross/src/exif_data.dart';
import 'package:dross/src/image_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dross/src/diskstats.dart';
import 'package:dross/src/scanner.dart';
import 'package:dross/src/secrets.dart';
import 'package:dross/src/shredder.dart';
import 'package:dross/src/thumbnails.dart';
import 'package:dross/src/update.dart';

void main() {
  test('groupKey assigns app data to its package and the rest to the top folder', () {
    expect(groupKey('$storageRoot/Android/data/org.telegram.messenger/cache/a.jpg'), ('org.telegram.messenger', true));
    expect(groupKey('$storageRoot/Android/media/com.whatsapp/WhatsApp/Media/x.jpg'), ('com.whatsapp', true));
    expect(groupKey('$storageRoot/DCIM/Camera/a b.jpg'), ('DCIM', false));
    expect(groupKey('$storageRoot/a.jpg'), ('(storage root)', false));
  });

  test('parseScan keeps spaces in names, sums sizes and ignores junk', () {
    final groups = parseScan('''
100 $storageRoot/DCIM/Camera/a b.jpg
50 $storageRoot/DCIM/x.jpg
7 $storageRoot/Android/data/kik.android/cache/t.png
garbage
12 /other/place.jpg
''');
    expect(groups.map((g) => g.id), ['DCIM', 'kik.android']);
    expect(groups.first.bytes, 150);
    expect(groups.first.paths, contains('$storageRoot/DCIM/Camera/a b.jpg'));
  });

  test('parseDiskstats reads per-package sizes', () {
    final u = parseDiskstats('''
App Size: 1
Package Names: ["a.b","c.d"]
App Sizes: [10,20]
App Data Sizes: [1,2]
Cache Sizes: [3,4]
''');
    expect(u['c.d']!.total, 26);
    expect(formatBytes(1500000), '1.50 MB');
  });

  test('shred refuses paths outside the shared storage or with quotes', () async {
    expect(await shred('/system/build.prop'), isFalse);
    expect(await shred("$storageRoot/it's.jpg"), isFalse);
  });

  test('Limiter never runs more than max jobs at once', () async {
    final l = Limiter(4);
    var running = 0, peak = 0;
    await Future.wait(List.generate(20, (_) => l.run(() async {
          peak = ++running > peak ? running : peak;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          running--;
        })));
    expect(peak, 4);
  });

  test('looksComplete rejects truncated JPEG/PNG and accepts whole ones', () {
    Uint8List jpeg(List<int> tail) => Uint8List.fromList([0xFF, 0xD8, ...List.filled(40, 1), ...tail]);
    expect(looksComplete(jpeg([0xFF, 0xD9])), isTrue);
    expect(looksComplete(jpeg([0xFF, 0xD9, 0, 0])), isTrue); // zero padding
    expect(looksComplete(jpeg([5, 6, 7])), isFalse);
    expect(looksComplete(jpeg([5, 0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70, 9, 9])), isTrue); // motion photo
    final png = [0x89, 0x50, 0x4E, 0x47, ...List.filled(30, 1)];
    expect(looksComplete(Uint8List.fromList([...png, 0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 1, 2, 3, 4])), isTrue);
    expect(looksComplete(Uint8List.fromList(png)), isFalse);
    expect(looksComplete(Uint8List(4)), isFalse);
  });

  test('readExif returns the raw tags of a JPEG with EXIF and nothing for one without', () async {
    // SOI, APP1 "Exif", little-endian TIFF with one IFD0 entry: Make = "Pixel", EOI.
    final withExif = Uint8List.fromList([
      0xFF, 0xD8, 0xFF, 0xE1, 0, 40, 0x45, 0x78, 0x69, 0x66, 0, 0, //
      0x49, 0x49, 0x2A, 0, 8, 0, 0, 0, // TIFF header
      1, 0, 0x0F, 0x01, 2, 0, 6, 0, 0, 0, 26, 0, 0, 0, // entry: tag 0x010F, ASCII, 6 bytes at offset 26
      0, 0, 0, 0, // no next IFD
      0x50, 0x69, 0x78, 0x65, 0x6C, 0, // "Pixel\0"
      0xFF, 0xD9,
    ]);
    expect((await readExif(withExif))['Image Make'], 'Pixel');
    expect(await readExif(Uint8List.fromList([0xFF, 0xD8, ...List.filled(40, 1), 0xFF, 0xD9])), isEmpty);
    expect(await readExif(Uint8List(0)), isEmpty);
  });

  test('leftoverKind classifies by location', () {
    const r = '/storage/emulated/0';
    expect(leftoverKind('$r/.trash-storage/DCIM/Camera/.trashed-1-a.jpg'), Leftover.trash);
    expect(leftoverKind('$r/DCIM/Camera/.trashed-1-a.jpg'), Leftover.trash);
    expect(leftoverKind('$r/Android/data/com.miui.gallery/files/gallery_disk_cache/full_size/x.0'), Leftover.thumbnail);
    expect(leftoverKind('$r/DCIM/.thumbnails/1.jpg'), Leftover.thumbnail);
    expect(leftoverKind('$r/Android/data/org.telegram.messenger/cache/a.jpg'), Leftover.appCache);
    expect(leftoverKind('$r/Android/media/com.whatsapp/WhatsApp/Media/.Statuses/a.jpg'), Leftover.appCache);
    expect(leftoverKind('$r/DCIM/Camera/a.jpg'), isNull);
    expect(leftoverKind('$r/Android/data/org.telegram.messenger/files/a.jpg'), isNull);
  });

  test('kindOf and riskOf sort files by extension', () {
    expect(kindOf('/a/b.JPG'), FileKind.image);
    expect(kindOf('/a/cache/abc.0'), FileKind.image);
    expect(kindOf('/a/b.pdf'), FileKind.document);
    expect(kindOf('/a/b.mp4'), FileKind.video);
    expect(kindOf('/a/b.opus'), FileKind.audio);
    expect(kindOf('/a/b.apk'), FileKind.risky);
    expect(riskOf('/a/b.apk'), 'Medium risk');
    expect(riskOf('/a/msgstore.db.crypt14'), 'High risk');
    expect(riskOf('/a/id.pem'), 'High risk');
    expect(riskOf('/a/b.pdf'), isNull);
  });

  test('parseScan groups documents and risky files with images', () {
    final g = parseScan('10 $storageRoot/Download/a.pdf\n20 $storageRoot/Download/k.kdbx\n30 $storageRoot/Download/p.jpg\n');
    expect(g.single.paths.length, 3);
  });

  test('appName uses the known table, else the first meaningful package word', () {
    expect(appName('com.whatsapp'), 'WhatsApp');
    expect(appName('org.telegram.messenger'), 'Telegram');
    expect(appName('com.acme.android.photoedit'), 'Acme');
  });

  test('relativeTarget keeps the folder structure and refuses unsafe paths', () {
    expect(relativeTarget('$storageRoot/DCIM/Camera/a.jpg'), ['DCIM', 'Camera', 'a.jpg'].join(Platform.pathSeparator));
    expect(relativeTarget('$storageRoot/../etc/passwd'), isNull);
    expect(relativeTarget('/data/local/a.jpg'), isNull);
  });

  test('parseAudit reads apps, accessibility services and device admins', () {
    final r = parseAudit([
      '@@ com.a com.android.vending',
      'android.permission.CAMERA: granted=true',
      'com.adjust.sdk',
      '@@ com.b null',
      '@@A',
      'com.svc/com.svc.Access:com.other/.Svc',
      '@@D',
      '  Enabled Device Admins (User 0, provisioningState: 0):',
      '    com.mdm/.AdminReceiver:',
      '      uid=10123',
      '    mPasswordOwner=-1',
    ].join('\n'));
    expect(r.apps.first.package, 'com.b'); // sideloaded (3) outweighs one permission + one tracker (2)
    expect(r.apps.first.sideloaded, isTrue);
    final a = r.apps.last;
    expect(a.permissions, {'CAMERA'});
    expect(a.trackers, {'Adjust'});
    expect(a.sideloaded, isFalse);
    expect(r.accessibility, ['com.svc', 'com.other']);
    expect(r.admins, ['com.mdm']);
  });

  test('parseHits names the secret type and masks the value', () {
    const r = '/storage/emulated/0/Download';
    final hits = parseHits([
      '$r/notes.txt:AKIAFAKEFAKEFAKEFAKE',
      '$r/notes.txt:AKIAFAKEFAKEFAKEFAKE', // same finding twice: kept once
      '$r/conf.json:password": "hunter2hunter2"',
      '$r/id.pem:-----BEGIN RSA PRIVATE KEY',
      'not a hit',
    ].join('\n'));
    expect(hits.length, 3);
    expect(hits.first.severity, 2); // high severity first
    final aws = hits.firstWhere((h) => h.type == 'AWS access key');
    expect(aws.preview, 'AKIA…KE (20 chars)');
    expect(aws.preview.contains('FAKEFAKEFAKE'), isFalse); // the full value is never kept
    expect(hits.firstWhere((h) => h.type.startsWith('Password')).preview, 'password: hunt…r2 (14 chars)');
    expect(hits.firstWhere((h) => h.type == 'Private key').preview, '-----BEGIN RSA PRIVATE KEY');
  });

  test('update check: version order, GitHub answer, and appVersion matches pubspec', () {
    expect(isNewer('0.1.10', '0.1.9'), isTrue);
    expect(isNewer('v1.0.0', '0.9.9'), isTrue);
    expect(isNewer('0.0.1', '0.0.1'), isFalse);
    expect(isNewer('0.0.1', '0.0.2'), isFalse);
    String body(String tag, String url) => '{"tag_name":"$tag","html_url":"$url"}';
    const page = 'https://github.com/o/dross/releases/tag/v0.0.2';
    expect(parseLatest(body('v9.9.9', page))?.version, '9.9.9');
    expect(parseLatest(body('v$appVersion', page)), isNull); // same version: nothing to offer
    expect(parseLatest(body('v9.0.0', 'https://evil.example/x')), isNull); // only GitHub pages are opened
    expect(parseLatest('{"message":"Not Found"}'), isNull);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(RegExp(r'^version: ([\d.]+)', multiLine: true).firstMatch(pubspec)!.group(1), appVersion);
  });

  test('restoreTarget gives the original name of an Android trash file, and nothing else', () {
    const d = '$storageRoot/DCIM/Camera';
    expect(restoreTarget('$d/.trashed-1767225600-IMG_0001.jpg'), '$d/IMG_0001.jpg');
    expect(restoreTarget('$d/.trashed-1767225600-my-photo-2.jpg'), '$d/my-photo-2.jpg'); // dashes in the name stay
    expect(restoreTarget('$d/.pending-1767225600-IMG_0001.jpg'), isNull); // an unfinished download, not a deletion
    expect(restoreTarget('$d/IMG_0001.jpg'), isNull);
    expect(restoreTarget('$storageRoot/.trash-storage/abc'), isNull); // no original name to go back to
    expect(restoreTarget('/data/local/.trashed-1-x.jpg'), isNull); // outside the shared storage
  });
}
