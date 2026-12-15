import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'adb.dart';

/// PDF in a PDF viewer, video in a video player, everything else (md, csv, txt, and any other file) as text.
void openViewer(BuildContext context, String path, int maxChars) {
  final ext = path.split('/').last.split('.').last.toLowerCase();
  final Widget body = switch (ext) {
    'pdf' => _PdfBody(path),
    'mp4' || 'mkv' || 'mov' || '3gp' || 'avi' || 'webm' => _VideoBody(path),
    _ => _TextBody(path, maxChars),
  };
  showDialog(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 720),
        child: Column(children: [
          Padding(padding: const EdgeInsets.all(8), child: SelectableText(path, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(child: body),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ]),
      ),
    ),
  );
}

class _TextBody extends StatelessWidget {
  const _TextBody(this.path, this.maxChars);
  final String path;
  final int maxChars;

  Future<(String, bool)> _load() async {
    // UTF-8 needs up to 4 bytes per character; one extra byte tells whether the file goes on.
    final bytes = await Adb.readHead(path, maxChars * 4 + 1);
    final text = utf8.decode(bytes, allowMalformed: true);
    final runes = text.runes.toList();
    return runes.length > maxChars ? (String.fromCharCodes(runes.take(maxChars)), true) : (text, false);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<(String, bool)>(
        future: _load(),
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError || s.data == null) return const Center(child: Text('Cannot read this file'));
          final (text, cut) = s.data!;
          return Column(children: [
            if (cut)
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.secondaryContainer,
                padding: const EdgeInsets.all(6),
                child: Text('Showing only the first $maxChars characters (change it in the preferences)'),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: SelectableText(text.isEmpty ? '(empty file)' : text,
                    style: const TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['Consolas', 'monospace'], fontSize: 12)),
              ),
            ),
          ]);
        },
      );
}

class _PdfBody extends StatelessWidget {
  const _PdfBody(this.path);
  final String path;
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: Adb.read(path),
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError || s.data == null || s.data!.isEmpty) return const Center(child: Text('Cannot read this file'));
          return PdfViewer.data(s.data!, sourceName: path,
              params: PdfViewerParams(loadingBannerBuilder: (_, _, _) => const Center(child: CircularProgressIndicator())));
        },
      );
}

final _openDir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}dross-open');

/// Copies of videos opened in the system player live here; wiped at every start and before every new open.
void cleanOpenedCopies() {
  try {
    if (_openDir.existsSync()) _openDir.deleteSync(recursive: true);
  } catch (_) {}
}

/// Videos open in the computer's default player (no native player plugin: those need CocoaPods on macOS).
// shortcut: the copy stays in the temp folder while the player is open and is only deleted at the next
// start or open; upgrade to an in-app player once a Swift Package Manager one covers mkv/webm too.
class _VideoBody extends StatefulWidget {
  const _VideoBody(this.path);
  final String path;
  @override
  State<_VideoBody> createState() => _VideoBodyState();
}

class _VideoBodyState extends State<_VideoBody> {
  String _status = 'Copying the video from the phone...';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      cleanOpenedCopies();
      final data = await Adb.read(widget.path);
      if (data.isEmpty) throw 'empty';
      await _openDir.create(recursive: true);
      final file = File('${_openDir.path}${Platform.pathSeparator}video.${widget.path.split('.').last}');
      await file.writeAsBytes(data);
      final cmd = Platform.isMacOS ? 'open' : Platform.isWindows ? 'explorer' : 'xdg-open';
      await Process.run(cmd, [file.path]);
      if (mounted) setState(() => _status = 'Opened in your default video player.');
    } catch (_) {
      if (mounted) setState(() => _status = 'Cannot read this file');
    }
  }

  @override
  Widget build(BuildContext context) => Center(child: Text(_status));
}
