import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mehta_restaurant/features/accounts/accounts_screen.dart';
import 'package:mehta_restaurant/features/reports/reports_screen.dart';
import 'package:mehta_restaurant/core/workspace_header.dart';
import 'package:mehta_restaurant/core/theme.dart';

void main() {
  for (final width in [320, 390, 574, 802, 1192]) {
    for (final screen in [const AccountsScreen(), const ReportsScreen()]) {
      testWidgets('${screen.runtimeType} workspace at $width', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width.toDouble(), 740);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(theme: width == 574 ? AppTheme.darkTheme : AppTheme.lightTheme, home: screen),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(WorkspaceHeader), findsOneWidget);
        if (screen is ReportsScreen) {
          await tester.tap(find.text('Month'));
          await tester.pumpAndSettle();
          expect(find.text('No bills for this period.'), findsOneWidget);
        }
      });
    }
  }
}
