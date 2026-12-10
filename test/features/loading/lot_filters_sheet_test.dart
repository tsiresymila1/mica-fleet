import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mica_fleet/core/theme/app_theme.dart';
import 'package:mica_fleet/features/loading/presentation/widgets/lot_filters.dart';

void main() {
  Future<List<List<LotFilterRule>?>> open(
    WidgetTester tester, [
    List<LotFilterRule> initial = const [],
  ]) async {
    final results = <List<LotFilterRule>?>[];
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  results.add(await showLotFilters(context, initial, const [])),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('filtre par date : choisir puis appliquer', (tester) async {
    final results = await open(tester);
    await tester.tap(find.text('Ajouter un critère'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tonnage (kg)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Date').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Choisir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Appliquer'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(results.single!.single.field, LotFilterField.date);
  });

  testWidgets('réinitialiser ferme la fenêtre', (tester) async {
    final results = await open(tester, const [
      LotFilterRule(LotFilterField.date, LotFilterOp.gte, '2026-01-01'),
    ]);
    await tester.tap(find.text('Réinitialiser'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(results.single, isEmpty);
  });
}
