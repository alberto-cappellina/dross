import 'package:flutter/material.dart';

import 'src/app_info.dart';
import 'src/audit_view.dart';
import 'src/diskstats.dart';
import 'src/download.dart';
import 'src/exif_dialog.dart';
import 'src/model.dart';
import 'src/recover_view.dart';
import 'src/scanner.dart';
import 'src/sifting_view.dart';
import 'src/prefs.dart';
import 'src/scroll_hint.dart';
import 'src/secrets_view.dart';
import 'src/thumbnails.dart';
import 'src/update.dart';
import 'src/viewers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  cleanOpenedCopies();
  runApp(const DrossApp());
}

class DrossApp extends StatelessWidget {
  const DrossApp({super.key, this.model, this.checkUpdate = checkForUpdate});
  final AppModel? model; // the demo passes its own
  final Future<Update?> Function() checkUpdate;
  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'Dross',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: Home(model: model, checkUpdate: checkUpdate),
    );
}

class Home extends StatefulWidget {
  const Home({super.key, this.model, this.checkUpdate = checkForUpdate});
  final AppModel? model; // injectable for tests
  final Future<Update?> Function() checkUpdate;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final model = widget.model ?? AppModel();

  @override
  void initState() {
    super.initState();
    loadMaxChars().then((n) => model.setMaxChars(n));
    model.refresh();
    _offerUpdate();
  }

  Future<void> _offerUpdate() async {
    final u = await widget.checkUpdate();
    if (u == null || !mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('A new version is available'),
        content: Text('Dross ${u.version} is out (you have $appVersion). Open the download page?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Later')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Download')),
        ],
      ),
    );
    if (go == true) openFolder(u.url); // "open" also opens a URL in the browser
  }

  Future<void> _preferences() async {
    final field = TextEditingController(text: '${model.maxChars}');
    var checking = false;
    Update? found;
    String? note;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Preferences · Dross $appVersion'),
        content: StatefulBuilder(builder: (c, setState) {
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: field,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Characters shown in the text viewer', helperText: 'Longer files are cut (100 - 1000000)'),
            ),
            const SizedBox(height: 24),
            Row(children: [
              OutlinedButton(
                onPressed: checking
                    ? null
                    : () async {
                        setState(() => checking = true);
                        final u = await widget.checkUpdate();
                        setState(() {
                          checking = false;
                          found = u;
                          note = u == null ? 'No newer version found.' : null;
                        });
                      },
                child: Text(checking ? 'Checking...' : 'Check for updates'),
              ),
              if (found != null) ...[
                const SizedBox(width: 12),
                FilledButton(onPressed: () => openFolder(found!.url), child: Text('Download ${found!.version}')),
              ],
            ]),
            if (found != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Dross ${found!.version} is out (you have $appVersion).')),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(note!)),
          ]);
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    final n = int.tryParse(field.text.trim());
    if (ok == true && n != null) {
      final v = n.clamp(100, 1000000);
      model.setMaxChars(v);
      await saveMaxChars(v);
    }
  }

  Future<void> _download() async {
    final dir = await model.downloadSelected();
    if (dir == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Saved in $dir'),
      action: SnackBarAction(label: 'Open folder', onPressed: () => openFolder(dir)),
      duration: const Duration(seconds: 10),
    ));
  }

  Future<void> _recover() async {
    final dir = await model.recoverToComputer();
    if (dir == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Recovered to $dir'),
      action: SnackBarAction(label: 'Open folder', onPressed: () => openFolder(dir)),
      duration: const Duration(seconds: 10),
    ));
  }

  Future<void> _confirmRestore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Restore ${model.recoverSel.length} files on ${model.device}?'),
        content: const Text(
          'Each file goes back to its original folder under its original name. If that name is taken, "(restored)" is added; '
          'nothing is overwritten. This changes the phone: Android may take a moment to show the files again in the gallery.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Restore')),
        ],
      ),
    );
    if (ok == true) await model.restoreOnPhone();
  }

  Future<void> _confirmShred() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Shred ${model.selected.length} images (${formatBytes(model.selectedBytes)}) from ${model.device}?'),
        content: const Text('Each file is overwritten with random bytes and deleted. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Shred permanently'),
          ),
        ],
      ),
    );
    if (ok == true) await model.shredSelected();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final g = model.current;
          return Scaffold(
            appBar: AppBar(
              title: SegmentedButton<Section>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10)),
                  segments: const [
                    ButtonSegment(value: Section.files, label: Text('File')),
                    ButtonSegment(value: Section.recover, label: Text('Recover')),
                    ButtonSegment(value: Section.audit, label: Text('Audit')),
                    ButtonSegment(value: Section.duplicates, label: Text('Duplicates')),
                    ButtonSegment(value: Section.secrets, label: Text('Secrets')),
                  ],
                  selected: {model.section},
                  onSelectionChanged: (v) => model.showSection(v.first),
                ),
              actions: [
                IconButton(tooltip: 'Preferences', icon: const Icon(Icons.settings_outlined), onPressed: _preferences),
                IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: model.busy || model.auditing || model.dupRunning || model.secretsRunning ? null : (model.auditView ? model.loadAudit : model.refresh)),
                if (model.section == Section.files) ...[
                PopupMenuButton<String>(
                  tooltip: 'Select',
                  enabled: !model.busy,
                  icon: const Icon(Icons.checklist),
                  onSelected: (v) {
                    if (v == 'group' && g != null) model.select(g.paths);
                    if (v == 'all') model.select(model.allPaths);
                    if (v == 'none') model.clearSelection();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'group', enabled: g != null, child: const Text('Select all in this group')),
                    const PopupMenuItem(value: 'all', child: Text('Select all files')),
                    const PopupMenuItem(value: 'none', child: Text('Select none')),
                  ],
                ),
                const SizedBox(width: 8),
                FilterChip(
                  tooltip: 'Show only images with EXIF data',
                  label: const Text('EXIF'),
                  selected: model.onlyExif,
                  onSelected: model.busy ? null : model.setOnlyExif,
                ),
                ],
                if (model.section == Section.recover) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Copy the selected files to this computer',
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.download),
                      label: Text('Recover to computer · ${model.recoverSel.length} · ${formatBytes(model.recoverBytes)}'),
                      onPressed: model.recoverSel.isEmpty || model.busy ? null : _recover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: "Put trash files back in their folder on the phone (only files from Android's trash can go back)",
                    child: FilledButton.icon(
                      icon: const Icon(Icons.restore),
                      label: const Text('Restore on phone'),
                      onPressed: model.canRestore && !model.busy ? _confirmRestore : null,
                    ),
                  ),
                ],
                if (model.section != Section.audit && model.section != Section.recover) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Download the selected files to this computer',
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.download),
                    label: Text('${model.selected.length}'),
                    onPressed: model.selected.isEmpty || model.busy ? null : _download,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                  icon: const Icon(Icons.delete_forever),
                  label: Text('Shred ${model.selected.length} · ${formatBytes(model.selectedBytes)}'),
                  onPressed: model.selected.isEmpty || model.busy ? null : _confirmShred,
                ),
                ],
                const SizedBox(width: 12),
              ],
            ),
            body: AbsorbPointer(
              absorbing: model.busy,
              child: model.section == Section.audit
                  ? AuditView(model)
                  : model.section == Section.recover
                  ? RecoverView(model)
                  : model.section == Section.duplicates
                      ? _DuplicatesView(model)
                      : model.section == Section.secrets
                          ? SecretsView(model)
                          : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 320,
                  // a touch darker than the page, so the sidebar reads as its own panel without a divider line
                  child: ColoredBox(
                    color: Color.alphaBlend(Colors.black.withValues(alpha: 0.045), Theme.of(context).scaffoldBackgroundColor),
                    child: _Sidebar(model),
                  ),
                ),
                Expanded(child: model.scanning ? SiftingView(model.status) : g == null ? (model.offline && !model.busy ? DeadSieveView(model.status) : Center(child: Text(model.status))) : _GroupView(model, g)),
              ]),
            ),
            // No `alignment` here: a Container with alignment would grow to the full body height.
            bottomNavigationBar: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(model.status, style: Theme.of(context).textTheme.bodySmall),
            ),
          );
        },
      );
}

/// Duplicates: one card per photo that exists in several places, with every copy shown and selectable.
class _DuplicatesView extends StatelessWidget {
  const _DuplicatesView(this.model);
  final AppModel model;

  static String _eta(Duration d) => SecretsView.eta(d);

  /// Asks before the heavy part starts, with what it will transfer and how long it should take.
  Future<void> _confirm(BuildContext context) async {
    final plan = model.duplicatePlan();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Start the duplicate search?'),
        content: Text(
          plan.fresh == 0
              ? 'The ${plan.total} images were already analysed in this session: the comparison will be instant.'
              : '${plan.fresh} images (${formatBytes(plan.bytes)}) will be downloaded from the phone and compared.\n\n'
                  'Estimated time: ${_eta(plan.eta)}. This is a rough guess: it depends on photo sizes and the USB cable.\n\n'
                  'You can cancel at any time. Keep the phone connected.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Start')),
        ],
      ),
    );
    if (ok == true) await model.findDuplicates();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (model.groups.isEmpty) return const Center(child: Text('Scan a device first (File section).'));
    if (model.dupRunning) {
      return Column(children: [
        Expanded(
          child: SiftingView(
            'Image ${model.dupDone}/${model.dupTotal}',
            title: 'Looking for duplicates...',
            progress: model.dupTotal == 0 ? null : model.dupDone / model.dupTotal,
          ),
        ),
        Padding(padding: const EdgeInsets.only(bottom: 12), child: TextButton(onPressed: model.cancelDuplicates, child: const Text('Cancel'))),
      ]);
    }
    final found = model.duplicates;
    if (found == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.copy_all_outlined, size: 48),
          const SizedBox(height: 12),
          Text('Find the same photo copied across apps or folders', style: t.titleMedium),
          const SizedBox(height: 4),
          const SizedBox(width: 460, child: Text('Every image (thumbnails and trash included) is downloaded and compared by similarity: with thousands of photos this can take several minutes.', textAlign: TextAlign.center)),
          const SizedBox(height: 16),
          FilledButton.icon(icon: const Icon(Icons.search), label: const Text('Find duplicates'), onPressed: model.busy ? null : () => _confirm(context)),
        ]),
      );
    }
    return ScrollHint(builder: (sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(child: Text(found.isEmpty ? 'No duplicates found' : '${found.length} photos found in several places', style: t.titleLarge)),
        OutlinedButton.icon(icon: const Icon(Icons.refresh), label: const Text('Search again'), onPressed: model.busy ? null : () => _confirm(context)),
      ]),
      const SizedBox(height: 8),
      for (final cluster in found)
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${cluster.length} copies in ${cluster.map((p) => groupKey(p).$1).toSet().length} places', style: t.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final p in cluster)
                  SizedBox(
                    width: 150,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(() {
                        final (id, isApp) = groupKey(p);
                        return isApp ? appName(id) : id;
                      }(), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium),
                      const SizedBox(height: 4),
                      SizedBox(height: 216, child: _Tile(model, p, model.dupSizes[p] ?? 0, key: ValueKey('dup|$p'))),
                    ]),
                  ),
              ]),
            ]),
          ),
        ),
    ]));
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar(this.model);
  final AppModel model;

  List<Widget> _section(BuildContext context, String title, List<ImageGroup> items) => [
        if (items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(title, style: Theme.of(context).textTheme.labelLarge),
          ),
        for (final g in items) _AppCard(model, g),
      ];

  @override
  Widget build(BuildContext context) => ScrollHint(
        builder: (c) => ListView(controller: c, padding: const EdgeInsets.symmetric(vertical: 8), children: [
        ..._section(context, 'Apps', model.groups.where((g) => g.isApp).toList()),
        ..._section(context, 'Folders', model.groups.where((g) => !g.isApp).toList()),
      ]));
}

/// One sidebar card: icon + name, package, then item count, size and leftovers.
class _AppCard extends StatelessWidget {
  const _AppCard(this.model, this.g);
  final AppModel model;
  final ImageGroup g;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = g.id == model.sidebar;
    final picked = g.paths.where(model.selected.contains).length;
    final left = g.paths.where((p) => leftoverKind(p) != null).length;
    final info = [
      '${picked > 0 ? '$picked/' : ''}${g.paths.length} items',
      formatBytes(g.bytes),
      if (left > 0) '$left leftovers',
    ].join(' · ');
    return Card(
      elevation: 0, // no shadow: a thin outline shows where one card ends and the next begins
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: on ? theme.colorScheme.primary : theme.colorScheme.outlineVariant, width: on ? 2 : 1),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: on ? theme.colorScheme.primaryContainer : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => model.open(g.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          // Two columns: the logo on top-left, then one text line per row.
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            g.isApp ? appIcon(g.id, size: 36) : const Icon(Icons.folder_outlined, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.isApp ? appName(g.id) : g.id, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                if (g.isApp) Padding(padding: const EdgeInsets.only(top: 2), child: Text(g.id, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall)),
                Padding(padding: const EdgeInsets.only(top: 2), child: Text(info, style: theme.textTheme.bodySmall)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _GroupView extends StatelessWidget {
  const _GroupView(this.model, this.group);
  final AppModel model;
  final ImageGroup group;

  String get _summary {
    final selected = group.paths.where(model.selected.contains).toList();
    final selBytes = selected.fold(0, (a, p) => a + (group.sizes[p] ?? 0));
    final u = model.usage[group.id];
    return [
      if (u != null) 'App: ${formatBytes(u.total)} (code ${formatBytes(u.app)}, data ${formatBytes(u.data)}, cache ${formatBytes(u.cache)})'
      else if (group.isApp) 'App size unavailable',
      'Files: ${group.paths.length} · ${formatBytes(group.bytes)}',
      'Selected: ${selected.length} · ${formatBytes(selBytes)}',
    ].join('   |   ');
  }

  @override
  Widget build(BuildContext context) {
    final counts = {for (final k in FileKind.values) k: group.paths.where((p) => kindOf(p) == k).length};
    final present = FileKind.values.where((k) => counts[k]! > 0).toList();
    final kind = present.contains(model.category) ? model.category : (present.firstOrNull ?? FileKind.image);
    final inKind = group.paths.where((p) => kindOf(p) == kind).toList();
    final left = inKind.where((p) => leftoverKind(p) != null).toList();
    final originals = inKind.where((p) => leftoverKind(p) == null).toList();
    // A group that is only leftovers (e.g. the trash folder) has nothing to show under Originali.
    final showLeft = left.isNotEmpty && (model.showLeftovers || originals.isEmpty);
    final paths = showLeft ? left : originals;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(children: [
            if (group.isApp) ...[appIcon(group.id, size: 36), const SizedBox(width: 12)],
            Flexible(child: Text(group.isApp ? appName(group.id) : group.id, style: Theme.of(context).textTheme.titleLarge)),
          ]),
        ),
        if (present.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SegmentedButton<FileKind>(
              showSelectedIcon: false,
              segments: [for (final k in present) ButtonSegment(value: k, label: Text('${k.label} (${counts[k]})'))],
              selected: {kind},
              onSelectionChanged: (v) => model.setCategory(v.first),
            ),
          ),
        if (left.isNotEmpty && originals.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text('Originals (${originals.length})')),
                ButtonSegment(value: true, label: Text('Leftovers (${left.length})')),
              ],
              selected: {showLeft},
              onSelectionChanged: (v) => model.setShowLeftovers(v.first),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('$_summary\nClick to select, magnifier to preview', style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: model.onlyExif && kind == FileKind.image
              ? _ExifOnly(key: ValueKey('${group.id}|$showLeft'), paths, (p) => _grid(p))
              : _grid(paths),
        ),
      ]);
  }

  Widget _grid(List<String> paths) => LayoutBuilder(builder: (_, box) {
            // Square previews: the cell is as tall as it is wide, plus a fixed strip for the text below.
            const pad = 16.0, gap = 12.0;
            final cols = ((box.maxWidth - 2 * pad + gap) / (150 + gap)).floor().clamp(1, 100);
            final w = (box.maxWidth - 2 * pad - (cols - 1) * gap) / cols;
            return GridView.builder(
              padding: const EdgeInsets.all(pad),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols, mainAxisSpacing: gap, crossAxisSpacing: gap, mainAxisExtent: w + 66),
              itemCount: paths.length,
              // Keyed by path: otherwise tiles are reused across groups and keep showing the old image.
              itemBuilder: (_, i) => kindOf(paths[i]) == FileKind.image
                  ? _Tile(model, paths[i], group.sizes[paths[i]] ?? 0, key: ValueKey(paths[i]))
                  : _FileTile(model, paths[i], group.sizes[paths[i]] ?? 0, key: ValueKey(paths[i])),
            );
  });
}

/// Loads every image of a group once to learn which ones have EXIF, then builds the grid with those only.
// shortcut: this transfers the whole group (cached afterwards), so a big group is slow the first time.
class _ExifOnly extends StatefulWidget {
  const _ExifOnly(this.paths, this.build, {super.key});
  final List<String> paths;
  final Widget Function(List<String>) build;
  @override
  State<_ExifOnly> createState() => _ExifOnlyState();
}

class _ExifOnlyState extends State<_ExifOnly> {
  final _with = <String>[];
  int _done = 0;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    for (final p in widget.paths) {
      Thumbnails.load(p, cancelled: () => _disposed).then((l) {
        if (_disposed) return;
        setState(() {
          _done++;
          if (l.exif?.isNotEmpty == true) _with.add(p);
        });
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.paths.length;
    final shown = widget.paths.where(_with.contains).toList(); // keeps the group's order
    return Column(children: [
      if (_done < total)
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: LinearProgressIndicator(value: total == 0 ? null : _done / total)),
      if (_done == total && shown.isEmpty) const Expanded(child: Center(child: Text('No images with EXIF data in this group'))),
      if (shown.isNotEmpty) Expanded(child: widget.build(shown)),
    ]);
  }
}

/// Anything that is not an image: an icon with the extension instead of a preview.
class _FileTile extends StatelessWidget {
  const _FileTile(this.model, this.path, this.size, {super.key});
  final AppModel model;
  final String path;
  final int size;

  static const _icons = {
    FileKind.document: Icons.description_outlined,
    FileKind.video: Icons.movie_outlined,
    FileKind.audio: Icons.audiotrack_outlined,
    FileKind.risky: Icons.warning_amber_rounded,
    FileKind.image: Icons.image_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final on = model.selected.contains(path);
    final accent = Theme.of(context).colorScheme.primary;
    final small = Theme.of(context).textTheme.labelSmall;
    final name = path.split('/').last;
    final risk = riskOf(path);
    final riskColor = risk == 'High risk' ? Theme.of(context).colorScheme.error : Colors.orange;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AspectRatio(
        aspectRatio: 1,
        child: Tooltip(
          message: path,
          child: GestureDetector(
            onTap: () => model.toggle(path),
            child: Stack(fit: StackFit.expand, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: ColoredBox(
                  color: const Color(0x26808080),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(_icons[kindOf(path)], size: 40, color: risk == null ? null : riskColor),
                    const SizedBox(height: 4),
                    Text(name.contains('.') ? '.${name.split('.').last.toUpperCase()}' : '', style: Theme.of(context).textTheme.titleSmall),
                  ]),
                ),
              ),
              if (on) DecoratedBox(decoration: BoxDecoration(border: Border.all(color: accent, width: 3), borderRadius: BorderRadius.circular(6))),
              Positioned(
                top: 2,
                left: 2,
                child: IconButton(
                  tooltip: 'Open',
                  iconSize: 20,
                  color: Colors.white,
                  style: IconButton.styleFrom(backgroundColor: Colors.black38),
                  icon: const Icon(Icons.visibility_outlined),
                  onPressed: () => openViewer(context, path, model.maxChars),
                ),
              ),
              if (leftoverKind(path) case final k?)
                Positioned(
                  bottom: 4,
                  left: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                    child: Text(k.text, style: const TextStyle(color: Colors.white, fontSize: 10)),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: Icon(on ? Icons.check_circle : Icons.circle_outlined, color: on ? accent : Colors.white, shadows: const [Shadow(blurRadius: 3)]),
              ),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
          Text(formatBytes(size), style: small),
          if (risk != null) Text(risk, style: small?.copyWith(color: riskColor, fontWeight: FontWeight.bold)),
        ]),
      ),
    ]);
  }
}

class _Tile extends StatefulWidget {
  const _Tile(this.model, this.path, this.size, {super.key});
  final AppModel model;
  final String path;
  final int size;
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  late final Future<Loaded> _data;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _data = Thumbnails.load(widget.path, cancelled: () => _disposed);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.path;
    final on = widget.model.selected.contains(path);
    final accent = Theme.of(context).colorScheme.primary;
    final small = Theme.of(context).textTheme.labelSmall;
    return FutureBuilder<Loaded>(
      future: _data,
      builder: (_, snap) {
        final done = snap.connectionState == ConnectionState.done;
        final loaded = snap.data;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1,
            child: Tooltip(
              message: path,
              child: GestureDetector(
                onTap: () => widget.model.toggle(path),
                child: Stack(fit: StackFit.expand, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: !done
                        ? const ColoredBox(color: Color(0x26808080), child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))))
                        : loaded?.image == null
                            ? const _Placeholder()
                            : RawImage(image: loaded!.image, fit: BoxFit.cover),
                  ),
                  if (on) DecoratedBox(decoration: BoxDecoration(border: Border.all(color: accent, width: 3), borderRadius: BorderRadius.circular(6))),
                  Positioned(
                    top: 2,
                    left: 2,
                    child: IconButton(
                      tooltip: 'Preview',
                      iconSize: 20,
                      color: Colors.white,
                      style: IconButton.styleFrom(backgroundColor: Colors.black38),
                      icon: const Icon(Icons.zoom_in),
                      onPressed: () => showDialog(context: context, builder: (_) => _Preview(path)),
                    ),
                  ),
                  if (leftoverKind(path) case final k?)
                    Positioned(
                      bottom: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                        child: Text(k.text, style: const TextStyle(color: Colors.white, fontSize: 10)),
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Icon(on ? Icons.check_circle : Icons.circle_outlined, color: on ? accent : Colors.white, shadows: const [Shadow(blurRadius: 3)]),
                  ),
                ]),
              ),
            ),
          ),
          // The whole strip under the photo is the EXIF link.
          Expanded(
            child: InkWell(
              onTap: loaded?.exif?.isNotEmpty == true ? () => showDialog(context: context, builder: (_) => ExifDialog(path, loaded!.exif!)) : null,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(path.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                  Text(formatBytes(widget.size), style: small),
                  if (!done)
                    Text('...', style: small)
                  else if (loaded?.exif == null)
                    Text('Unreadable', style: small)
                  else if (loaded!.exif!.isEmpty)
                    Text('No EXIF data', style: small)
                  else
                    Text('EXIF data', style: small?.copyWith(color: accent, decoration: TextDecoration.underline, decorationColor: accent)),
                ]),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

/// Shown instead of any image that cannot be read or decoded.
class _Placeholder extends StatelessWidget {
  const _Placeholder();
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0x26808080),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.broken_image_outlined),
          const SizedBox(height: 4),
          Text('Unreadable', style: Theme.of(context).textTheme.labelSmall),
        ]),
      );
}

class _Preview extends StatelessWidget {
  const _Preview(this.path);
  final String path;

  @override
  Widget build(BuildContext context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800, maxHeight: 700),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Expanded(
              child: FutureBuilder<Loaded>(
                future: Thumbnails.load(path, width: 1600),
                builder: (_, s) => s.connectionState != ConnectionState.done
                    ? const Center(child: CircularProgressIndicator())
                    : s.data?.image == null
                        ? const _Placeholder()
                        : RawImage(image: s.data!.image, fit: BoxFit.contain),
              ),
            ),
            Padding(padding: const EdgeInsets.all(8), child: SelectableText(path, style: Theme.of(context).textTheme.bodySmall)),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ]),
        ),
      );
}
