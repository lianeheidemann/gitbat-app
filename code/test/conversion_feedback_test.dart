import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/ui/percent_progress_ring.dart';
import 'package:gitbat/core/ui/technical_details_dialog.dart';

// Progresso e log da conversão, os mesmos em Editar vídeo e Converter
// formato.

void main() {
  Future<double?> ringValue(WidgetTester tester, double value) async {
    await tester.pumpWidget(
      MaterialApp(home: PercentProgressRing(value: value)),
    );
    return tester
        .widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        )
        .value;
  }

  testWidgets('sem progresso ainda, o anel roda indefinido', (tester) async {
    expect(await ringValue(tester, 0), isNull);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('com progresso, mostra a porcentagem arredondada', (
    tester,
  ) async {
    expect(await ringValue(tester, 0.426), 0.426);
    expect(find.text('43%'), findsOneWidget);
  });

  testWidgets('a porcentagem nunca passa de 100', (tester) async {
    await ringValue(tester, 1.2);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('detalhes técnicos mostram o log inteiro e fecham', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTechnicalDetailsDialog(context, 'erro X'),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('erro X'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    expect(find.text('erro X'), findsNothing);
  });
}
