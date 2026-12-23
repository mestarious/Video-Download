import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vidgrab/main.dart';
import 'package:vidgrab/settings.dart';

void main() {
  // Phone portrait, phone landscape with a side cutout, and a tablet in landscape.
  const screens = [(Size(390, 844), EdgeInsets.only(top: 47, bottom: 34)), (Size(844, 390), EdgeInsets.only(left: 47, bottom: 21)), (Size(1280, 800), EdgeInsets.only(top: 24, bottom: 24))];
  for (final (size, pad) in screens) {
    for (final (name, w) in [('onboarding', const Onboarding()), ('how to', const HowToScreen()), ('info', const InfoScreen('Terms', termsText))]) {
      testWidgets('$name fits at $size', (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        t.view.padding = FakeViewPadding(left: pad.left, top: pad.top, bottom: pad.bottom);
        t.view.viewPadding = FakeViewPadding(left: pad.left, top: pad.top, bottom: pad.bottom);
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(theme: appTheme(Brightness.light), home: w));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  }
}
