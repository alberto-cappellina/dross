import 'adb.dart';

/// What one installed (third-party) app is allowed to do and carries.
class AppAudit {
  AppAudit(this.package, this.installer);
  final String package;
  final String installer; // "null" when the phone does not know who installed it
  final Set<String> permissions = {}; // dangerous permissions granted, short names
  final Set<String> trackers = {};

  bool get sideloaded => !_stores.contains(installer);
  int get weight => (sideloaded ? 3 : 0) + trackers.length + permissions.length;
}

class AuditResult {
  AuditResult(this.apps, this.accessibility, this.admins);
  final List<AppAudit> apps; // riskiest first
  final List<String> accessibility; // packages with an enabled accessibility service
  final List<String> admins; // packages that are device administrators
}

const _stores = {
  'com.android.vending', // Google Play
  'com.sec.android.app.samsungapps',
  'com.amazon.venezia',
  'com.huawei.appmarket',
  'com.xiaomi.mipicks',
  'com.xiaomi.market',
  'com.heytap.market',
  'com.bbk.appstore',
  'org.fdroid.fdroid',
};

const _dangerous = [
  'CAMERA', 'RECORD_AUDIO', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION', 'ACCESS_BACKGROUND_LOCATION',
  'READ_CONTACTS', 'WRITE_CONTACTS', 'READ_SMS', 'RECEIVE_SMS', 'SEND_SMS', 'READ_CALL_LOG', 'READ_PHONE_STATE',
  'CALL_PHONE', 'READ_CALENDAR', 'BODY_SENSORS', 'ACTIVITY_RECOGNITION', 'READ_EXTERNAL_STORAGE',
  'READ_MEDIA_IMAGES', 'READ_MEDIA_VIDEO', 'READ_MEDIA_AUDIO',
];

// Known tracker SDKs by package prefix. They show up in the app's component list (dumpsys), but only components
// with an intent filter or provider do, so this finds many trackers, not all of them.
// shortcut: partial detection; the complete way is scanning every APK's classes (what Exodus Privacy does).
const trackerTable = {
  'com.google.android.gms.ads': 'Google AdMob',
  'com.google.android.gms.measurement': 'Google Analytics',
  'com.google.firebase.crashlytics': 'Crashlytics',
  'com.facebook.ads': 'Facebook Audience Network',
  'com.facebook.appevents': 'Facebook Analytics',
  'com.adjust.sdk': 'Adjust',
  'com.appsflyer': 'AppsFlyer',
  'com.onesignal': 'OneSignal',
  'com.braze': 'Braze',
  'com.appboy': 'Braze',
  'com.mixpanel': 'Mixpanel',
  'com.amplitude': 'Amplitude',
  'com.applovin': 'AppLovin',
  'com.unity3d.ads': 'Unity Ads',
  'com.vungle': 'Vungle',
  'com.ironsource': 'ironSource',
  'com.inmobi': 'InMobi',
  'com.flurry': 'Flurry',
  'com.segment.analytics': 'Segment',
  'com.microsoft.appcenter': 'App Center',
  'com.kochava': 'Kochava',
  'io.branch': 'Branch',
  'com.chartboost': 'Chartboost',
  'com.startapp': 'StartApp',
  'com.yandex.metrica': 'Yandex Metrica',
  'com.huawei.hms.analytics': 'Huawei Analytics',
};

String _esc(String s) => s.replaceAll('.', r'\.');

final _rx = [
  'android\\.permission\\.(${_dangerous.join('|')}): granted=true',
  ...trackerTable.keys.map(_esc),
].join('|');

/// [onProgress] gets (apps done, total, package being checked) so the UI can show "3/20".
// shortcut: one adb call per app (about 0.3 s each); upgrade to batches if hundreds of apps feel slow.
Future<AuditResult> runAudit({void Function(int done, int total, String package)? onProgress}) async {
  final apps = <(String, String)>[];
  for (final l in (await Adb.shell('pm list packages -3 -i')).split('\n')) {
    final m = RegExp(r'^package:(\S+)\s+installer=(\S+)').firstMatch(l.trim());
    if (m != null) apps.add((m.group(1)!, m.group(2)!));
  }
  // adb gives an empty answer, not an error, when the phone is gone: say so instead of showing "0 apps".
  if (apps.isEmpty) throw 'no apps found, is the phone connected and authorised?';
  final out = StringBuffer();
  for (var i = 0; i < apps.length; i++) {
    final (p, installer) = apps[i];
    onProgress?.call(i, apps.length, p);
    out.writeln('@@ $p $installer');
    out.writeln(await Adb.shell("dumpsys package $p | grep -oE '$_rx' | sort -u"));
  }
  onProgress?.call(apps.length, apps.length, '');
  out.writeln('@@A');
  out.writeln(await Adb.shell('settings get secure enabled_accessibility_services'));
  out.writeln('@@D');
  out.writeln(await Adb.shell("dumpsys device_policy | sed -n '/Enabled Device Admins/,/mPasswordOwner/p'"));
  return parseAudit(out.toString());
}

AuditResult parseAudit(String out) {
  final apps = <AppAudit>[];
  final accessibility = <String>[];
  final admins = <String>[];
  AppAudit? app;
  var section = 'apps';
  for (final raw in out.split('\n')) {
    final line = raw.trimRight();
    if (line == '@@A') {
      section = 'a';
    } else if (line == '@@D') {
      section = 'd';
    } else if (section == 'apps') {
      if (line.startsWith('@@ ')) {
        final p = line.substring(3).split(' ');
        apps.add(app = AppAudit(p[0], p.length > 1 ? p[1] : 'null'));
      } else if (app != null && line.isNotEmpty) {
        final m = RegExp(r'^android\.permission\.(\w+): granted=true$').firstMatch(line);
        if (m != null) {
          app.permissions.add(m.group(1)!);
        } else if (trackerTable.containsKey(line)) {
          app.trackers.add(trackerTable[line]!);
        }
      }
    } else if (section == 'a') {
      if (line.isNotEmpty && line != 'null') {
        accessibility.addAll(line.split(':').map((c) => c.split('/').first).toSet());
      }
    } else {
      final m = RegExp(r'^\s+([\w.]+)/\S+:\s*$').firstMatch(line);
      if (m != null && !admins.contains(m.group(1))) admins.add(m.group(1)!);
    }
  }
  apps.sort((a, b) => b.weight.compareTo(a.weight));
  return AuditResult(apps, accessibility.toSet().toList(), admins);
}
