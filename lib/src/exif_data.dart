import 'dart:typed_data';

import 'package:exif/exif.dart';

/// Raw EXIF tags as `name -> printable value`, sorted by name. Empty when the file has none or cannot be parsed.
Future<Map<String, String>> readExif(Uint8List data) async {
  try {
    final tags = await readExifFromBytes(data);
    final keys = tags.keys.toList()..sort();
    return {for (final k in keys) k: _cap(tags[k]!.printable)};
  } catch (_) {
    return {};
  }
}

String _cap(String s) => s.length > 400 ? '${s.substring(0, 400)}...' : s;
