import 'package:flutter/material.dart';

import 'scroll_hint.dart';

/// The EXIF tags exactly as read from the file, one `name: value` per line.
class ExifDialog extends StatelessWidget {
  const ExifDialog(this.path, this.exif, {super.key});
  final String path;
  final Map<String, String> exif;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(path.split('/').last, overflow: TextOverflow.ellipsis),
        content: SizedBox(
          width: 640,
          height: 480,
          child: ScrollHint(
            builder: (c) => SingleChildScrollView(
              controller: c,
              child: SelectableText(
                exif.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
                style: const TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['Consolas', 'monospace'], fontSize: 12),
              ),
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      );
}
