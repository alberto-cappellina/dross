import 'package:flutter/material.dart';

import 'app_info.dart';
import 'audit.dart';
import 'scroll_hint.dart';
import 'sifting_view.dart';
import 'model.dart';

/// The Audit section: device-wide settings first (accessibility, administrators), then one card per app.
class AuditView extends StatelessWidget {
  const AuditView(this.model, {super.key});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final r = model.audit;
    if (model.auditing) {
      final total = model.auditTotal;
      return SiftingView(
        model.auditCurrent.isEmpty ? 'Reading the device settings...' : 'Scanning app ${model.auditDone + 1}/$total · ${appName(model.auditCurrent)}',
        title: 'Auditing your apps...',
        progress: total == 0 ? null : model.auditDone / total,
      );
    }
    if (model.auditError != null) return Center(child: Text(model.auditError!));
    if (r == null) return const Center(child: Text('No audit yet'));
    final t = Theme.of(context).textTheme;
    return ScrollHint(builder: (sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
      Text('Device', style: t.titleLarge),
      const SizedBox(height: 8),
      _Row(Icons.accessibility_new, 'Active accessibility services', r.accessibility,
          'They can read the screen and act on your behalf: keep them only if you recognise them.'),
      _Row(Icons.admin_panel_settings_outlined, 'Device administrators', r.admins,
          'They can lock or wipe the phone and block uninstalling.'),
      const SizedBox(height: 16),
      Text('Installed apps (${r.apps.length}), most exposed first', style: t.titleLarge),
      const SizedBox(height: 8),
      for (final a in r.apps) _AppCard(a),
    ]));
  }
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.title, this.packages, this.hint);
  final IconData icon;
  final String title;
  final List<String> packages;
  final String hint;
  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        child: ListTile(
          leading: Icon(icon, color: packages.isEmpty ? null : Colors.orange),
          title: Text(packages.isEmpty ? '$title: none' : '$title: ${packages.map(appName).join(', ')}'),
          subtitle: Text(packages.isEmpty ? hint : '${packages.join(', ')}\n$hint'),
          isThreeLine: packages.isNotEmpty,
        ),
      );
}

class _AppCard extends StatelessWidget {
  const _AppCard(this.a);
  final AppAudit a;

  Widget _chip(BuildContext c, String text, Color color) =>
      Chip(label: Text(text, style: const TextStyle(fontSize: 11)), backgroundColor: color.withValues(alpha: 0.18), visualDensity: VisualDensity.compact, side: BorderSide.none);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bad = Theme.of(context).colorScheme.error;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          appIcon(a.package, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(appName(a.package), style: t.titleSmall),
              Text(a.package, style: t.bodySmall),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 0, children: [
                if (a.sideloaded) _chip(context, a.installer == 'null' ? 'Outside the store' : 'Outside the store (${a.installer})', Colors.orange),
                for (final tr in (a.trackers.toList()..sort())) _chip(context, 'Tracker: $tr', bad),
                for (final p in (a.permissions.toList()..sort())) _chip(context, p, Colors.blueGrey),
                if (!a.sideloaded && a.trackers.isEmpty && a.permissions.isEmpty) _chip(context, 'No findings', Colors.green),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
