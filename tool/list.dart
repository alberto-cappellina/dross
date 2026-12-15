// ignore_for_file: avoid_print
// Headless check: `dart run tool/list.dart` prints the groups found on the connected phone.
import 'package:dross/src/adb.dart';
import 'package:dross/src/diskstats.dart';
import 'package:dross/src/scanner.dart';

Future<void> main() async {
  final state = await Adb.deviceState();
  if (state != 'device') return print('No usable device ($state)');
  print(await Adb.deviceName());
  final usage = await loadUsage();
  for (final g in await scan()) {
    print('${g.paths.length}\t${formatBytes(g.bytes)}\t${g.isApp ? 'app' : 'dir'}\t${g.id}\t${usage[g.id] == null ? '-' : formatBytes(usage[g.id]!.total)}');
  }
}
