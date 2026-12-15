import 'package:flutter/material.dart';

// shortcut: the phone does not expose app labels or icons without pulling every APK (up to ~175 MB each, and
// adaptive icons are binary XML), so the name comes from the package and the "icon" is a coloured initial.
// Upgrade: pull base.apk with aapt2 for the real label, or ship a bigger table of known apps.
const _known = {
  'com.whatsapp': 'WhatsApp',
  'com.whatsapp.w4b': 'WhatsApp Business',
  'org.telegram.messenger': 'Telegram',
  'com.facebook.katana': 'Facebook',
  'com.instagram.android': 'Instagram',
  'com.miui.gallery': 'MIUI Gallery',
  'com.google.android.apps.photos': 'Google Photos',
  'com.google.android.gm': 'Gmail',
  'kik.android': 'Kik',
  'com.duolingo': 'Duolingo',
  'com.ants360.yicamera.international': 'Yi Home',
};
const _generic = {'android', 'app', 'apps', 'mobile', 'international', 'messenger', 'client', 'free', 'lite'};

String appName(String package) {
  final known = _known[package];
  if (known != null) return known;
  final parts = package.split('.').skip(1).where((p) => !_generic.contains(p) && p.isNotEmpty);
  final word = parts.firstOrNull ?? package;
  return word[0].toUpperCase() + word.substring(1);
}

Widget appIcon(String package, {double size = 32}) {
  final name = appName(package);
  final hue = (package.hashCode.abs() % 360).toDouble();
  return CircleAvatar(
    radius: size / 2,
    backgroundColor: HSLColor.fromAHSL(1, hue, 0.45, 0.42).toColor(),
    child: Text(name[0].toUpperCase(), style: TextStyle(color: Colors.white, fontSize: size * 0.5, fontWeight: FontWeight.bold)),
  );
}
