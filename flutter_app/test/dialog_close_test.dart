import 'package:cryptota/ui/dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(void Function(BuildContext) close) => MaterialApp(
  home: Builder(
    builder: (page) => Scaffold(
      body: TextButton(
        onPressed: () => showDialog<void>(
          context: page,
          builder: (dialog) => AlertDialog(
            actions: [
              TextButton(
                onPressed: () => close(dialog),
                child: const Text('OK'),
              ),
            ],
          ),
        ),
        child: const Text('home'),
      ),
    ),
  ),
);

void main() {
  testWidgets('a plain pop called twice removes the home screen', (t) async {
    await t.pumpWidget(
      _app((c) {
        Navigator.pop(c);
        Navigator.pop(c);
      }),
    );
    await t.tap(find.text('home'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('home'), findsNothing, reason: 'documents the old bug');
  });

  testWidgets('closeDialog called twice keeps the home screen', (t) async {
    await t.pumpWidget(
      _app((c) {
        closeDialog(c);
        closeDialog(c);
      }),
    );
    await t.tap(find.text('home'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(find.text('OK'), findsNothing);
  });

  testWidgets('closeDialog tapped twice keeps the home screen', (t) async {
    await t.pumpWidget(_app(closeDialog));
    await t.tap(find.text('home'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.tap(find.text('OK'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(find.text('OK'), findsNothing);
  });

  testWidgets('closeDialog after system back does nothing', (t) async {
    late BuildContext dialogContext;
    await t.pumpWidget(_app((c) => dialogContext = c));
    await t.tap(find.text('home'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.binding.handlePopRoute();
    expect(closeDialog(dialogContext), isFalse);
    await t.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
