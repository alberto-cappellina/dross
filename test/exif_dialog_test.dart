import 'package:dross/src/exif_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _show(WidgetTester t, int tags) => t.pumpWidget(MaterialApp(
      home: Scaffold(body: ExifDialog('/x/a.jpg', {for (var i = 0; i < tags; i++) 'Tag $i': 'value $i'})),
    ));

void main() {
  testWidgets('long EXIF list shows the scroll hint until the user scrolls', (t) async {
    await _show(t, 200);
    await t.pump();
    expect(find.text('Scroll'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -100));
    await t.pump();
    expect(find.text('Scroll'), findsNothing);
  });

  testWidgets('short EXIF list has no scroll hint', (t) async {
    await _show(t, 3);
    await t.pump();
    expect(find.text('Scroll'), findsNothing);
  });
}
