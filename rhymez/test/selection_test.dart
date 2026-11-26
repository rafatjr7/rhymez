import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/main.dart';
import 'package:rhymez/player/player_controller.dart';

import 'widget_test.dart' as fixtures;

void main() {
  testWidgets('a song can be chosen, and the choice deleted', (tester) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PlayerController();
    addTearDown(player.dispose);
    await tester.pumpWidget(RhymezApp(library: library, player: player));

    await tester.longPress(find.text('Ya Salem').first);
    await tester.pumpAndSettle();

    expect(find.text('1 chosen'), findsOneWidget);
    expect(library.tracks.length, 3);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Delete 1 songs?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Delete'),
      ),
    );
    await tester.pumpAndSettle();

    expect(library.tracks.length, 2);
    expect(find.text('Ya Salem'), findsNothing);
  });

  testWidgets('the song options offer a delete', (tester) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PlayerController();
    addTearDown(player.dispose);
    await tester.pumpWidget(RhymezApp(library: library, player: player));

    await tester.tap(find.byTooltip('Song options').first);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Delete song'),
      120,
      scrollable: find.byType(Scrollable).last,
    );

    expect(find.text('Delete song'), findsOneWidget);
    expect(find.text('Remove from library'), findsOneWidget);
    expect(find.text('Edit details'), findsOneWidget);
  });
}
