import 'dart:convert';

import 'adb.dart';

class AppUsage {
  const AppUsage(this.app, this.data, this.cache);
  final int app, data, cache;
  int get total => app + data + cache;
}

/// Per-package storage as reported by the system (`dumpsys diskstats`); a periodic snapshot, so it can lag.
Future<Map<String, AppUsage>> loadUsage() async {
  try {
    return parseDiskstats(await Adb.shell('dumpsys diskstats'));
  } catch (_) {
    return {};
  }
}

Map<String, AppUsage> parseDiskstats(String out) {
  List<dynamic> array(String key) {
    for (final line in out.split('\n')) {
      if (line.startsWith('$key: [')) return jsonDecode(line.substring(key.length + 2)) as List<dynamic>;
    }
    return const [];
  }

  final names = array('Package Names'), app = array('App Sizes'), data = array('App Data Sizes'), cache = array('Cache Sizes');
  int n(List<dynamic> a, int i) => i < a.length ? (a[i] as num).toInt() : 0;
  return {for (var i = 0; i < names.length; i++) names[i] as String: AppUsage(n(app, i), n(data, i), n(cache, i))};
}

/// Decimal units, like the macOS Finder.
String formatBytes(int b) {
  if (b < 1000) return '$b B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var v = b / 1000, i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  return '${v.toStringAsFixed(v < 10 ? 2 : (v < 100 ? 1 : 0))} ${units[i]}';
}
