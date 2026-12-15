import 'package:dross/src/sifting_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SiftingView animates and shows the scan message', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SiftingView('Scanning Pixel 7...'))));
    expect(find.text('Scanning Pixel 7...'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await t.pump(const Duration(seconds: 1)); // frames render without errors
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('SiftingView shows a custom title and a determinate progress bar', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SiftingView('Scanning app 3/20 · Telegram', title: 'Auditing your apps...', progress: 0.15))));
    expect(find.text('Auditing your apps...'), findsOneWidget);
    expect(find.text('Scanning app 3/20 · Telegram'), findsOneWidget);
    expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.15);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('DeadSieveView shows the message under the knocked-out sieve', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: DeadSieveView('No device connected.'))));
    expect(find.text('No device connected.'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
