import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:octop_mobile/core/theme/octop_theme.dart';
import 'package:octop_mobile/core/theme/octop_tokens.dart';
import 'package:octop_mobile/features/auth/activation_screen.dart';

void main() {
  testWidgets('激活页能渲染出地址、激活码和设备名', (tester) async {
    final colors = octopColors(OctopPalette.rose, false);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildOctopTheme(colors),
        home: Scaffold(
          body: ActivationScreen(
            initialEndpoint: 'http://192.168.1.100:8089',
            busy: false,
            error: null,
            hint: null,
            onActivate: (_, __, ___) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('激活设备'), findsOneWidget);
    expect(find.text('激活'), findsOneWidget);
    expect(find.text('扫描二维码'), findsOneWidget);
  });
}
