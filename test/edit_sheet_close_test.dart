import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/profile_screen.dart' show closeEditSheet;

// Profile's edit sheet while it saves (a Career Goal save reads and writes
// several documents, so it can take a few seconds). Profile needs a Firebase
// app, so this page opens a sheet built the same way: a modal bottom sheet,
// closing blocked while saving, a dropdown that stays enabled, and Save that
// waits for the save and then closes the sheet with the app's own
// closeEditSheet. Like _editCareerGoal, the page keeps the running save and
// takes its result from there once the sheet is closed (Profile's code is
// checked for the same steps in outdated_results_test.dart).

const _saved = 'Career Goal updated successfully.';

class _Run {
  /// The save in progress (the transaction).
  final transaction = Completer<String>();

  /// The running save, kept by the page as _editCareerGoal keeps it.
  Future<String>? saving;

  /// What the sheet closed with ('open' while it is open).
  Object? sheetResult = 'open';

  /// What the page got in the end, once the save was done.
  String? pageResult;
}

Widget _app(_Run run) {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => _ProfilePage(run)),
            ),
            child: const Text('Open Profile'),
          ),
        ),
      ),
    ),
  );
}

class _ProfilePage extends StatelessWidget {
  const _ProfilePage(this.run);

  final _Run run;

  Future<void> _edit(BuildContext context) async {
    var isSaving = false;
    String? selected = 'a';

    run.sheetResult = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Future<void> save() async {
            setSheetState(() => isSaving = true);
            final result = await (run.saving = run.transaction.future);
            if (!sheetContext.mounted) return;
            closeEditSheet(sheetContext, result);
          }

          return PopScope(
            canPop: !isSaving,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selected,
                      items: const [
                        DropdownMenuItem(value: 'a', child: Text('Goal A')),
                        DropdownMenuItem(value: 'b', child: Text('Goal B')),
                      ],
                      onChanged: (value) =>
                          setSheetState(() => selected = value),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSaving
                                ? null
                                : () => Navigator.pop(sheetContext),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isSaving ? null : save,
                            child: isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(),
                                  )
                                : const Text('Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    // The result comes from the running save, however the sheet closed.
    final running = run.saving;
    if (running == null) return;
    run.pageResult = await running;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Profile page'),
            ElevatedButton(
              onPressed: () => _edit(context),
              child: const Text('Edit'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lets a menu or dialog open while the Save spinner keeps turning (it never
/// settles while saving).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens Profile, then the sheet, and taps Save: the save is now running.
Future<void> _openAndSave(WidgetTester tester, _Run run) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(_app(run));
  await tester.tap(find.text('Open Profile'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save'));
  await tester.pump();

  expect(find.byType(CircularProgressIndicator), findsOneWidget);
}

void main() {
  testWidgets('with nothing over the sheet, Save closes it with the result',
      (tester) async {
    final run = _Run();
    await _openAndSave(tester, run);

    run.transaction.complete(_saved);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Cancel'), findsNothing);
    expect(run.sheetResult, _saved);
    expect(run.pageResult, _saved);
    expect(find.text('Profile page'), findsOneWidget);
  });

  testWidgets('a dropdown menu open when the save ends is closed first, then '
      'the sheet', (tester) async {
    final run = _Run();
    await _openAndSave(tester, run);

    // The dropdown stays enabled while saving.
    await tester.tap(find.text('Goal A'));
    await _settle(tester);
    expect(find.text('Goal B'), findsWidgets);

    run.transaction.complete(_saved);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();

    // Not stuck with a spinner: menu and sheet are gone, the page has the
    // result and is still open.
    expect(find.text('Goal B'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(run.sheetResult, _saved);
    expect(run.pageResult, _saved);
    expect(find.text('Profile page'), findsOneWidget);
  });

  testWidgets('a dialog open over the sheet when the save ends is closed '
      'first, then the sheet', (tester) async {
    final run = _Run();
    await _openAndSave(tester, run);

    // Another flow of the page opens a dialog over the sheet.
    final dialog = showDialog<bool>(
      context: tester.element(find.text('Profile page')),
      builder: (_) => const AlertDialog(title: Text('A dialog')),
    );
    await _settle(tester);
    expect(find.text('A dialog'), findsOneWidget);

    run.transaction.complete(_saved);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();

    expect(await dialog, isNull);
    expect(find.text('A dialog'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
    expect(run.sheetResult, _saved);
    expect(run.pageResult, _saved);
    expect(find.text('Profile page'), findsOneWidget);
  });

  testWidgets('a sheet swiped away while saving: the page still gets the '
      "save's result once it is done", (tester) async {
    final run = _Run();
    await _openAndSave(tester, run);

    // Back and a tap outside are blocked while saving; a swipe is not.
    await tester.fling(find.text('Cancel'), const Offset(0, 400), 1500);
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsNothing);
    expect(run.sheetResult, isNull);
    expect(run.pageResult, isNull);

    run.transaction.complete(_saved);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(run.pageResult, _saved);
    expect(find.text('Profile page'), findsOneWidget);
  });

  testWidgets('a save that ends while the swiped sheet is still closing '
      'never closes the page under it', (tester) async {
    final run = _Run();
    await _openAndSave(tester, run);

    // A short, quick swipe: the sheet slides out over the next frames.
    await tester.fling(find.text('Cancel'), const Offset(0, 60), 1500);
    await tester.pump();
    // The sheet is on its way out, still on screen.
    expect(find.text('Cancel'), findsOneWidget);
    expect(run.sheetResult, isNull);

    run.transaction.complete(_saved);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();

    expect(find.text('Cancel'), findsNothing);
    expect(find.text('Profile page'), findsOneWidget);
    expect(find.text('Open Profile'), findsNothing);
    expect(run.pageResult, _saved);
  });
}
