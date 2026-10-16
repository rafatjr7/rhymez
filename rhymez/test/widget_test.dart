import 'package:alaa_core/alaa_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/main.dart';

void main() {
  testWidgets('shows the app name', (WidgetTester tester) async {
    await tester.pumpWidget(const RhymezApp());

    expect(find.text('Rhymez'), findsOneWidget);
    expect(find.byIcon(Icons.library_music), findsOneWidget);
  });

  testWidgets('renders a result computed by alaa_core', (WidgetTester tester) async {
    await tester.pumpWidget(const RhymezApp());

    expect(
      find.text('alaa_core parsed 2 lyric lines, synced'),
      findsOneWidget,
    );
    expect(
      find.text('active @20s: "Is this just fantasy?"'),
      findsOneWidget,
    );
  });

  test('core is reachable from the app package', () {
    final doc = parseLrc('[00:01.00]one');
    expect(doc.isSynced, isTrue);
  });
}