import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/career_analysis/career_analysis_screen.dart';
import 'package:masra/widgets/analysis_update_prompt.dart';

// The dialog shown after the CV is replaced in Profile. Its main button is
// not tapped: AI Career Analysis needs a Firebase app.

const _body =
    'Your new CV is saved. Your results were based on your old CV, so run '
    'AI Career Analysis again. Then start a new review in CV Improvement '
    'Assistant.';

/// A page with an "Open" button that shows the dialog, as Profile does.
Widget _launcher() {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => showAnalysisUpdatePrompt(context),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

/// A phone screen of this size in dp, with an optional larger text size.
void _setPhone(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.pumpWidget(_launcher());
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('says what the old results were based on and where to go', (
    tester,
  ) async {
    await tester.pumpWidget(_launcher());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Update Your Results'), findsOneWidget);
    expect(find.text(_body), findsOneWidget);
    expect(find.text('Go to AI Career Analysis'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Run Analysis'), findsNothing);
  });

  testWidgets('Later closes the dialog and opens nothing', (tester) async {
    await tester.pumpWidget(_launcher());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(CareerAnalysisScreen), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  // At 200% text on a small phone the message is taller than the screen. A
  // dialog that does not scroll cuts it off with no sign, and the last
  // sentence (where to start the new CV review) is lost.
  testWidgets('the whole message can be read at 200% text on a small phone', (
    tester,
  ) async {
    _setPhone(tester, const Size(360, 640), textScale: 2);
    await _openDialog(tester);
    expect(tester.takeException(), isNull);

    // The message is laid out at its full height, not cut to fit.
    final message = tester.renderObject<RenderParagraph>(find.text(_body));
    expect(
      message.size.height,
      greaterThanOrEqualTo(message.getMaxIntrinsicHeight(message.size.width)),
    );

    // Scrolled to the end, the last line of the message is in view.
    final scrollView = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Scrollable),
    );
    expect(scrollView, findsOneWidget);
    final position = tester.state<ScrollableState>(scrollView).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(
      tester.getRect(find.text(_body)).bottom,
      lessThanOrEqualTo(tester.getRect(scrollView).bottom),
    );

    // The buttons stay on screen below the message.
    expect(tester.getRect(find.text('Later')).bottom, lessThanOrEqualTo(640));
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  // On a 360 phone the dialog is 280 wide, and "Go to AI Career Analysis" and
  // "Later" do not fit on one row. Stacked, they are centred like the rest of
  // the dialog, and the main button is on top.
  testWidgets('on a 360 phone the buttons stack centred, main button on top', (
    tester,
  ) async {
    _setPhone(tester, const Size(360, 640));
    await _openDialog(tester);
    expect(tester.takeException(), isNull);

    final main = tester.getRect(
      find.widgetWithText(TextButton, 'Go to AI Career Analysis'),
    );
    final later = tester.getRect(find.widgetWithText(TextButton, 'Later'));
    final dialog = tester.getRect(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first,
    );

    expect(main.bottom, lessThanOrEqualTo(later.top));
    expect(main.center.dx, moreOrLessEquals(dialog.center.dx, epsilon: 1));
    expect(later.center.dx, moreOrLessEquals(dialog.center.dx, epsilon: 1));
  });
}
