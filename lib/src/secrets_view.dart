import 'package:flutter/material.dart';

import 'app_info.dart';
import 'diskstats.dart';
import 'model.dart';
import 'scanner.dart';
import 'scroll_hint.dart';
import 'secrets.dart';
import 'sifting_view.dart';

/// Secrets section: API keys, tokens, private keys and passwords found in text files, grouped by file.
class SecretsView extends StatelessWidget {
  const SecretsView(this.model, {super.key});
  final AppModel model;

  static String eta(Duration d) {
    if (d.inSeconds < 60) return 'less than a minute';
    final m = (d.inSeconds / 60).round();
    if (m == 1) return 'about a minute';
    return m < 60 ? 'about $m minutes' : 'about ${m ~/ 60} h ${m % 60} min';
  }

  /// Asks first, saying what will be searched and roughly how long it takes.
  Future<void> _confirm(BuildContext context) async {
    final plan = await secretPlan();
    final units = (await secretUnits()).length;
    if (!context.mounted) return;
    // shortcut: about 0.45 s per folder (one adb call each) plus a little per file, measured on two phones
    // (86 folders: 25 s on a Samsung, 139 folders: 66 s on a Pixel); upgrade to a running average.
    final seconds = (units * 0.45 + plan.files * 0.02).ceil();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Start the search for secrets?'),
        content: Text(
          '${plan.files} text files (${formatBytes(plan.bytes)}) will be searched for API keys, tokens, private keys and '
          'passwords. The search runs on the phone: nothing is downloaded.\n\n'
          'Estimated time: ${eta(Duration(seconds: seconds))}. This is a rough guess.\n\n'
          'Found values are shown masked (first 4 and last 2 characters). PDFs, DOCX and databases are not searched.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Start')),
        ],
      ),
    );
    if (ok == true) await model.findSecrets();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (model.groups.isEmpty) return const Center(child: Text('Scan a device first (File section).'));
    if (model.secretsRunning) {
      return Column(children: [
        Expanded(
          child: SiftingView(
            'Searching ${model.secretsDone + 1}/${model.secretsTotal} · ${model.secretsCurrent.split('/').last}',
            title: 'Looking for secrets...',
            progress: model.secretsTotal == 0 ? null : model.secretsDone / model.secretsTotal,
          ),
        ),
        Padding(padding: const EdgeInsets.only(bottom: 12), child: TextButton(onPressed: model.cancelSecrets, child: const Text('Cancel'))),
      ]);
    }
    final hits = model.secrets;
    if (hits == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.vpn_key_outlined, size: 48),
          const SizedBox(height: 12),
          Text('Find keys, tokens and passwords left in text files', style: t.titleMedium),
          const SizedBox(height: 4),
          const SizedBox(width: 460, child: Text('Text, JSON, XML, logs and config files are searched on the phone for known key formats.', textAlign: TextAlign.center)),
          const SizedBox(height: 16),
          FilledButton.icon(icon: const Icon(Icons.search), label: const Text('Find secrets'), onPressed: model.busy ? null : () => _confirm(context)),
        ]),
      );
    }
    final byFile = <String, List<SecretHit>>{};
    for (final h in hits) {
      byFile.putIfAbsent(h.path, () => []).add(h);
    }
    final files = byFile.entries.toList()
      ..sort((a, b) => b.value.map((h) => h.severity).reduce((x, y) => x > y ? x : y).compareTo(a.value.map((h) => h.severity).reduce((x, y) => x > y ? x : y)));
    final scheme = Theme.of(context).colorScheme;
    return ScrollHint(
      builder: (sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text(files.isEmpty ? 'No secrets found' : '${hits.length} findings in ${files.length} files', style: t.titleLarge)),
          OutlinedButton.icon(icon: const Icon(Icons.refresh), label: const Text('Search again'), onPressed: model.busy ? null : () => _confirm(context)),
        ]),
        const SizedBox(height: 8),
        for (final e in files)
          Card(
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: scheme.outlineVariant)),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => model.toggle(e.key),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12, top: 2),
                    child: Icon(model.selected.contains(e.key) ? Icons.check_circle : Icons.circle_outlined, color: model.selected.contains(e.key) ? scheme.primary : null),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.key.split('/').last, style: t.titleSmall),
                      Text(() {
                        final (id, isApp) = groupKey(e.key);
                        return '${isApp ? appName(id) : id} · ${formatBytes(model.extraSizes[e.key] ?? _sizeInGroups(e.key))}';
                      }(), style: t.bodySmall),
                      const SizedBox(height: 6),
                      for (final h in e.value)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(children: [
                            Chip(
                              label: Text(h.type, style: const TextStyle(fontSize: 11)),
                              backgroundColor: (h.severity == 2 ? scheme.error : h.severity == 1 ? Colors.orange : Colors.blueGrey).withValues(alpha: 0.18),
                              visualDensity: VisualDensity.compact,
                              side: BorderSide.none,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: SelectableText(h.preview, style: const TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['Consolas', 'monospace'], fontSize: 12))),
                          ]),
                        ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  int _sizeInGroups(String path) {
    for (final g in model.groups) {
      final s = g.sizes[path];
      if (s != null) return s;
    }
    return 0;
  }
}
