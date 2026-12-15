import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'adb.dart';
import 'exif_data.dart';
import 'image_check.dart';

/// Runs at most [max] jobs at a time.
class Limiter {
  Limiter(this.max);
  final int max;
  int _running = 0;
  final _waiting = <Completer<void>>[];

  Future<T> run<T>(Future<T> Function() job) async {
    if (_running >= max) {
      final c = Completer<void>();
      _waiting.add(c);
      await c.future; // the slot is handed over, _running stays the same
    } else {
      _running++;
    }
    try {
      return await job();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeAt(0).complete();
      } else {
        _running--;
      }
    }
  }
}

/// What was loaded for one file. [image] is null when it cannot be shown (placeholder);
/// [exif] is null when the file itself could not be read, empty when it has no EXIF.
class Loaded {
  const Loaded(this.image, this.exif);
  final ui.Image? image;
  final Map<String, String>? exif;
}

/// Loads images from the phone. Anything unreadable (missing, truncated, not decodable) comes back without an
/// image, which the UI shows as a placeholder.
///
/// Decoding is done here, not by the widgets: Image.memory cancels a decode when its widget goes away, and
/// that race crashed the engine. Here a decode always runs to completion, and only validated files reach it.
// shortcut: whole files are transferred and decoded images stay in an LRU that is never disposed explicitly
// (the GC frees them); upgrade to device-side thumbnails if very large photos feel slow.
class Thumbnails {
  static final _net = Limiter(4);
  static final _decode = Limiter(2);
  static final _cache = <String, Loaded>{};

  /// Where file bytes come from: the phone. The demo (tool/demo.dart) swaps in local pictures.
  static Future<Uint8List> Function(String path) reader = Adb.read;

  static Future<Loaded> load(String path, {int width = 300, bool Function()? cancelled}) async {
    final key = '$width|$path';
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    final data = await _net.run(() async {
      if (cancelled?.call() == true) return Uint8List(0); // scrolled away before its turn
      try {
        return await reader(path);
      } catch (_) {
        return Uint8List(0);
      }
    });
    if (data.isEmpty) return const Loaded(null, null);
    final exif = width == 300 ? await readExif(data) : null; // only the grid needs it
    if (!looksComplete(data)) return Loaded(null, exif);
    final image = await _decode.run(() async {
      try {
        final codec = await ui.instantiateImageCodec(data, targetWidth: width);
        final frame = await codec.getNextFrame();
        codec.dispose();
        return frame.image;
      } catch (_) {
        return null;
      }
    });
    if (image == null) return Loaded(null, exif);
    final loaded = Loaded(image, exif);
    _cache[key] = loaded;
    if (_cache.length > 300) _cache.remove(_cache.keys.first);
    return loaded;
  }
}
