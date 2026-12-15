import 'package:flutter/material.dart';

import 'app_info.dart';
import 'diskstats.dart';
import 'model.dart';
import 'scanner.dart';
import 'scroll_hint.dart';
import 'thumbnails.dart';

/// Recover section: what the phone still holds of deleted files. Trash keeps the original; a thumbnail is a small copy.
class RecoverView extends StatelessWidget {
  const RecoverView(this.model, {super.key});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (model.groups.isEmpty) return const Center(child: Text('Scan a device first (File section).'));
    final items = model.recoverables;
    if (items.isEmpty) return const Center(child: Text('Nothing to recover: no trash or thumbnails found on this phone.'));
    final byGroup = <String, List<({String path, String group, bool app, Leftover kind, int size})>>{};
    for (final r in items) {
      byGroup.putIfAbsent(r.group, () => []).add(r);
    }
    for (final l in byGroup.values) {
      l.sort((a, b) => a.kind == b.kind ? b.size.compareTo(a.size) : a.kind.index.compareTo(b.kind.index)); // trash first
    }
    final total = items.fold(0, (a, r) => a + r.size);
    final scheme = Theme.of(context).colorScheme;
    return ScrollHint(
      builder: (sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text('${items.length} recoverable files · ${formatBytes(total)}', style: t.titleLarge)),
          TextButton(onPressed: model.busy ? null : () => model.setRecover(items.map((r) => r.path)), child: const Text('Select all')),
          TextButton(onPressed: model.busy || model.recoverSel.isEmpty ? null : () => model.setRecover(const []), child: const Text('Select none')),
        ]),
        const SizedBox(height: 4),
        Text(
          'Trash holds the original file. A thumbnail is only a small copy, so a recovered picture can be low quality. '
          'Recover copies files to this computer; Restore puts trash files back in their folder on the phone.',
          style: t.bodySmall,
        ),
        for (final e in byGroup.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
            child: Text(e.value.first.app ? appName(e.key) : e.key, style: t.titleMedium),
          ),
          for (final r in e.value)
            Card(
              elevation: 0,
              margin: const EdgeInsets.symmetric(vertical: 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: model.recoverSel.contains(r.path) ? scheme.primary : scheme.outlineVariant),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: model.busy ? null : () => model.toggleRecover(r.path),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    Icon(model.recoverSel.contains(r.path) ? Icons.check_circle : Icons.circle_outlined, color: model.recoverSel.contains(r.path) ? scheme.primary : null),
                    const SizedBox(width: 12),
                    _Thumb(r.path),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((restoreTarget(r.path) ?? r.path).split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
                        Text(
                          '${r.kind == Leftover.trash ? 'Trash · original file' : 'Thumbnail · reduced copy'} · ${formatBytes(r.size)}',
                          style: t.bodySmall,
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}

class _Thumb extends StatefulWidget {
  const _Thumb(this.path);
  final String path;
  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  late final Future<Loaded> _data = Thumbnails.load(widget.path, width: 120, cancelled: () => _disposed);
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 56,
        height: 56,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: FutureBuilder<Loaded>(
            future: _data,
            builder: (_, s) => s.data?.image != null
                ? RawImage(image: s.data!.image, fit: BoxFit.cover)
                : ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Icon(s.connectionState == ConnectionState.done ? Icons.insert_drive_file_outlined : Icons.hourglass_empty, size: 22),
                  ),
          ),
        ),
      );
}
