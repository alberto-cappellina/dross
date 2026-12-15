import 'package:dross/main.dart';
import 'package:dross/src/model.dart';
import 'package:dross/src/scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeModel extends AppModel {
  @override
  Future<void> refresh() async {
    device = 'Test Phone (123)';
    final g = ImageGroup('com.whatsapp', true);
    for (var i = 0; i < 8; i++) {
      final p = '$storageRoot/Android/media/com.whatsapp/img$i.jpg';
      g.paths.add(p);
      g.sizes[p] = 1000 * (i + 1);
    }
    groups = [g, ImageGroup('DCIM', false)..paths.add('$storageRoot/DCIM/a.jpg')..sizes['$storageRoot/DCIM/a.jpg'] = 50];
    status = '$device: 9 images';
    _openFirst();
    notifyListeners();
  }

  void _openFirst() => open(groups.first.id);
}

void main() {
  testWidgets('after a scan the first group is open and its images are listed', (t) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Home(model: _FakeModel())));
    await t.pump();
    expect(find.text('img0.jpg'), findsOneWidget);
    expect(find.text('img7.jpg'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(2)); // sidebar cards are laid out
    expect(find.text('com.whatsapp'), findsOneWidget); // package on the second line
    expect(find.text('8 items · 36.0 KB'), findsOneWidget);
    expect(find.text('1.00 KB'), findsOneWidget); // size under each photo
    // The EXIF line under each photo is '...' while loading, or 'Unreadable' when it fails at once (no adb on CI, fake files).
    expect(find.text('...').evaluate().length + find.text('Unreadable').evaluate().length, greaterThan(0));
    await t.tap(find.byTooltip('$storageRoot/Android/media/com.whatsapp/img0.jpg')); // the photo selects, the strip below opens EXIF
    await t.pump();
    expect(find.textContaining('Shred 1'), findsOneWidget);
    // Switching group must rebuild the tiles for the new paths, not reuse the old ones.
    await t.tap(find.text('DCIM'));
    await t.pump();
    expect(find.text('img0.jpg'), findsNothing);
    expect(find.byKey(const ValueKey('$storageRoot/DCIM/a.jpg')), findsOneWidget);
    // The EXIF filter shows an image only once it is known to have EXIF (fake files never load here).
    await t.tap(find.text('EXIF'));
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('$storageRoot/DCIM/a.jpg')), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget); // still checking: nothing shown until EXIF is known
    await t.pump(const Duration(seconds: 5)); // let tooltip timers expire
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the duplicates search asks for confirmation with an estimate first', (t) async {
    _wide(t);
    await t.pumpWidget(MaterialApp(home: Home(model: _FakeModel())));
    await t.pump();
    await t.tap(find.text('Duplicates'));
    await t.pump();
    await t.tap(find.text('Find duplicates'));
    await t.pump();
    expect(find.text('Start the duplicate search?'), findsOneWidget);
    expect(find.textContaining('4 images'), findsOneWidget); // only 5 KB+ images count
    expect(find.textContaining('Estimated time: less than a minute'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pump();
    expect(find.text('Find duplicates'), findsOneWidget); // nothing started
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the Secrets section offers the search and explains it', (t) async {
    _wide(t);
    await t.pumpWidget(MaterialApp(home: Home(model: _FakeModel())));
    await t.pump();
    await t.tap(find.text('Secrets'));
    await t.pump();
    expect(find.text('Find secrets'), findsOneWidget);
    expect(find.textContaining('searched on the phone'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a newer release is offered at start, with Later and Download', (t) async {
    _wide(t);
    await t.pumpWidget(MaterialApp(
      home: Home(model: _FakeModel(), checkUpdate: () async => (version: '0.0.2', url: 'https://github.com/o/dross/releases/tag/v0.0.2')),
    ));
    await t.pump();
    await t.pump();
    expect(find.text('A new version is available'), findsOneWidget);
    expect(find.textContaining('Dross 0.0.2 is out'), findsOneWidget);
    await t.tap(find.text('Later'));
    await t.pump();
    expect(find.text('A new version is available'), findsNothing);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Preferences has a button that checks for updates and offers the download', (t) async {
    _wide(t);
    var asked = 0;
    await t.pumpWidget(MaterialApp(
      home: Home(
        model: _FakeModel(),
        // the start-up check finds nothing; the button's check then finds a release
        checkUpdate: () async => ++asked == 1 ? null : (version: '0.0.2', url: 'https://github.com/o/dross/releases/tag/v0.0.2'),
      ),
    ));
    await t.pump();
    await t.tap(find.byTooltip('Preferences'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Check for updates'), findsOneWidget);
    await t.tap(find.text('Check for updates'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Dross 0.0.2 is out'), findsOneWidget);
    expect(find.text('Download 0.0.2'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Recover lists trash and thumbnails and enables the buttons once something is picked', (t) async {
    _wide(t);
    final m = _FakeModel();
    final trash = '$storageRoot/DCIM/.trashed-1767225600-old.jpg';
    final thumb = '$storageRoot/DCIM/.thumbnails/1.jpg';
    await t.pumpWidget(MaterialApp(home: Home(model: m)));
    await t.pump();
    final g = m.groups.firstWhere((g) => !g.isApp); // the fake model fills its groups on the first frame
    g.paths..add(trash)..add(thumb);
    g.sizes[trash] = 2000;
    g.sizes[thumb] = 500;
    m.open(g.id); // any public change makes the model notify
    await t.pump();
    await t.tap(find.text('Recover'));
    await t.pump();
    expect(find.text('old.jpg'), findsOneWidget); // shown under its original name
    expect(find.textContaining('Trash · original file'), findsOneWidget);
    expect(find.textContaining('Thumbnail · reduced copy'), findsOneWidget);
    OutlinedButton recover() => t.widget<OutlinedButton>(find.byWidgetPredicate((w) => w is OutlinedButton));
    expect(recover().onPressed, isNull); // nothing picked yet
    await t.tap(find.text('old.jpg'));
    await t.pump();
    expect(recover().onPressed, isNotNull);
    expect(m.canRestore, isTrue); // a trash file can go back on the phone
    await t.tap(find.textContaining('Thumbnail · reduced copy'));
    await t.pump();
    expect(m.canRestore, isFalse); // a thumbnail cannot
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
  });
}

void _wide(WidgetTester t) {
  t.view.physicalSize = const Size(1200, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}
