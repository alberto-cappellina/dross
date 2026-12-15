import 'dart:typed_data';
import 'dart:ui' as ui;

import 'image_check.dart';

/// Two images count as the same photo when their hashes differ by at most this many of the 64 bits.
const maxHashDistance = 10;

int hamming(int a, int b) {
  var x = a ^ b, n = 0;
  while (x != 0) {
    x &= x - 1;
    n++;
  }
  return n;
}

/// Difference hash: shrink to 9x8, compare each pixel with its right neighbour (64 bits). Survives resizing and
/// recompression; rotated or mirrored copies hash differently. Null when the file cannot be decoded safely, and
/// for near-flat images (blank screens, solid colours), which would all look alike.
Future<int?> perceptualHash(Uint8List data) async {
  if (!looksComplete(data)) return null;
  try {
    final codec = await ui.instantiateImageCodec(data, targetWidth: 9, targetHeight: 8);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final px = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    double g(int x, int y) {
      final o = (y * 9 + x) * 4;
      return 0.299 * px.getUint8(o) + 0.587 * px.getUint8(o + 1) + 0.114 * px.getUint8(o + 2);
    }

    var h = 0;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        h = (h << 1) | (g(x, y) > g(x + 1, y) ? 1 : 0);
      }
    }
    return hamming(h, 0) < 8 ? null : h;
  } catch (_) {
    return null;
  }
}

/// Groups of 2+ paths whose hashes are within [maxBits]. Each group is built around one seed image (not chained
/// through neighbours), so a slow drift of similar photos cannot merge into one giant group.
List<List<String>> clusterHashes(Map<String, int> hashes, {int maxBits = maxHashDistance}) {
  final paths = hashes.keys.toList();
  final taken = <String>{};
  final out = <List<String>>[];
  for (final seed in paths) {
    if (taken.contains(seed)) continue;
    final group = [seed];
    for (final other in paths) {
      if (other != seed && !taken.contains(other) && hamming(hashes[seed]!, hashes[other]!) <= maxBits) group.add(other);
    }
    if (group.length > 1) {
      taken.addAll(group);
      out.add(group);
    }
  }
  return out;
}
