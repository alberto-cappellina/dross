import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dross/src/duplicates.dart';
import 'package:flutter_test/flutter_test.dart';

/// A PNG of a left-to-right gradient (or its mirror), at any size.
Future<Uint8List> _png(int size, {bool mirrored = false}) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  final shader = ui.Gradient.linear(
    ui.Offset(mirrored ? size.toDouble() : 0, 0),
    ui.Offset(mirrored ? 0 : size.toDouble(), 0),
    [const ui.Color(0xFF000000), const ui.Color(0xFFFFFFFF), const ui.Color(0xFF204080)],
    [0, 0.6, 1],
  );
  c.drawRect(ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), ui.Paint()..shader = shader);
  c.drawCircle(ui.Offset(size * 0.3, size * 0.5), size * 0.15, ui.Paint()..color = const ui.Color(0xFFFF0000));
  final img = await rec.endRecording().toImage(size, size);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  test('hamming counts differing bits', () {
    expect(hamming(0, 0), 0);
    expect(hamming(0xFF, 0), 8);
    expect(hamming(-1, 0), 64);
  });

  test('clusterHashes groups close hashes around a seed and ignores loners', () {
    final g = clusterHashes({'a': 0, 'b': 0x7, 'c': 0xFFFFFFFFFFFF, 'd': 0xFFFFFFFFFFFE});
    expect(g.length, 2);
    expect(g.any((x) => x.toSet().containsAll({'a', 'b'})), isTrue);
    expect(clusterHashes({'a': 0, 'b': 0xFFFFFFFF}), isEmpty);
  });

  testWidgets('the same picture at two sizes hashes close, a mirrored one far', (t) async {
    await t.runAsync(() async {
      final big = await perceptualHash(await _png(256));
      final small = await perceptualHash(await _png(80));
      final mirror = await perceptualHash(await _png(256, mirrored: true));
      expect(big, isNotNull);
      expect(small, isNotNull);
      expect(hamming(big!, small!), lessThanOrEqualTo(maxHashDistance));
      expect(mirror, isNotNull);
      expect(hamming(big, mirror!), greaterThan(maxHashDistance));
    });
  });
}
