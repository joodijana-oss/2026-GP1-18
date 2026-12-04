import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/career_analysis/career_analysis_screen.dart';
import 'package:masra/theme/app_colors.dart';
import 'package:masra/theme/app_radii.dart';
import 'package:masra/theme/app_text_styles.dart';
import 'package:masra/widgets/analysis_update_prompt.dart';

// The dialog shown in Profile after the CV is replaced or the career goal is
// changed, when saved results were removed. Its main button is not tapped:
// AI Career Analysis needs a Firebase app.

const _title = 'Results Removed';

/// The message for each reason the results were removed.
const _messages = {
  AnalysisUpdateReason.newCv:
      'Results and profile sections from the old CV were removed. Run AI '
      'Career Analysis. It fills them from your new CV. Then use CV '
      'Improvement Assistant.',
  AnalysisUpdateReason.newCareerGoal:
      'Results based on the old career goal were removed. Profile sections '
      'from your CV are kept. Run AI Career Analysis. Then use CV '
      'Improvement Assistant.',
};

/// A page with an "Open" button that shows the dialog, as Profile does.
/// With no [reason] the dialog is opened without one.
Widget _launcher([AnalysisUpdateReason? reason]) {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => reason == null
                ? showAnalysisUpdatePrompt(context)
                : showAnalysisUpdatePrompt(context, reason: reason),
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

Future<void> _openDialog(
  WidgetTester tester, [
  AnalysisUpdateReason? reason,
]) async {
  await tester.pumpWidget(_launcher(reason));
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// Notes each page pushed over the launcher and removes it before it is
/// built (AI Career Analysis needs a Firebase app).
class _PushedPages extends NavigatorObserver {
  final pages = <Widget>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! MaterialPageRoute || previousRoute == null) return;
    final navigator = route.navigator!;
    pages.add(route.builder(navigator.context));
    scheduleMicrotask(() => navigator.removeRoute(route));
  }
}

/// Opens the dialog and returns what it gives back to Profile.
Future<bool?> _dialogResult(
  WidgetTester tester,
  Future<void> Function() close, {
  _PushedPages? pushed,
}) async {
  bool? result;
  await tester.pumpWidget(
    MaterialApp(
      navigatorObservers: [?pushed],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async => result = await showAnalysisUpdatePrompt(
                context,
                reason: AnalysisUpdateReason.newCareerGoal,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);

  await close();
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.byType(AlertDialog), findsNothing);
  return result;
}

void main() {
  test('each reason has its own message', () {
    expect(_messages.keys, AnalysisUpdateReason.values);
    expect(_messages.values.toSet(), hasLength(_messages.length));
  });

  for (final reason in AnalysisUpdateReason.values) {
    final message = _messages[reason]!;

    testWidgets('${reason.name}: says what was removed and where to go', (
      tester,
    ) async {
      await _openDialog(tester, reason);

      // One title for both reasons, and only this reason's message.
      expect(find.text(_title), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      for (final other in _messages.values) {
        if (other != message) expect(find.text(other), findsNothing);
      }
      expect(find.text('Update Your Results'), findsNothing);

      // The icon and both buttons are the same for both reasons.
      final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
      expect((dialog.icon! as Icon).icon, Icons.document_scanner_outlined);
      expect(
        find.widgetWithText(TextButton, 'Go to AI Career Analysis'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Later'), findsOneWidget);
      expect(find.byType(TextButton), findsNWidgets(2));
      expect(find.text('Run Analysis'), findsNothing);
    });

    testWidgets('${reason.name}: Later closes the dialog and opens nothing', (
      tester,
    ) async {
      await _openDialog(tester, reason);

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(CareerAnalysisScreen), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    // At 200% text on a small phone the message is taller than the screen. A
    // dialog that does not scroll cuts it off with no sign, and the last
    // sentence (where to go after the analysis) is lost.
    testWidgets('${reason.name}: the whole message can be read at 200% text '
        'on a small phone', (tester) async {
      _setPhone(tester, const Size(360, 640), textScale: 2);
      await _openDialog(tester, reason);
      expect(tester.takeException(), isNull);

      // The message is laid out at its full height, not cut to fit.
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(message),
      );
      expect(
        paragraph.size.height,
        greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicHeight(paragraph.size.width),
        ),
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
        tester.getRect(find.text(message)).bottom,
        lessThanOrEqualTo(tester.getRect(scrollView).bottom),
      );

      // The buttons stay on screen below the message.
      expect(tester.getRect(find.text('Later')).bottom, lessThanOrEqualTo(640));
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  // Profile shows its success message after the dialog, so the dialog does
  // not hide it, but only when the user stayed on Profile.
  group('what the dialog gives back', () {
    testWidgets('Later: false', (tester) async {
      final result = await _dialogResult(
        tester,
        () => tester.tap(find.text('Later')),
      );
      expect(result, isFalse);
    });

    testWidgets('Back: false', (tester) async {
      final result = await _dialogResult(
        tester,
        () => tester.binding.handlePopRoute(),
      );
      expect(result, isFalse);
    });

    testWidgets('a tap outside the dialog: false', (tester) async {
      final result = await _dialogResult(
        tester,
        () => tester.tapAt(const Offset(10, 10)),
      );
      expect(result, isFalse);
    });

    testWidgets('Go to AI Career Analysis: it opens, then true', (
      tester,
    ) async {
      final pushed = _PushedPages();
      final result = await _dialogResult(
        tester,
        () => tester.tap(find.text('Go to AI Career Analysis')),
        pushed: pushed,
      );
      expect(pushed.pages, hasLength(1));
      expect(pushed.pages.single, isA<CareerAnalysisScreen>());
      expect(result, isTrue);
    });
  });

  testWidgets('opened without a reason, it shows the new CV message', (
    tester,
  ) async {
    await _openDialog(tester);

    expect(find.text(_title), findsOneWidget);
    expect(find.text(_messages[AnalysisUpdateReason.newCv]!), findsOneWidget);
  });

  // The dialog looks as it always did: only the words changed.
  testWidgets('the icon, title, message and buttons keep their look', (
    tester,
  ) async {
    await _openDialog(tester, AnalysisUpdateReason.newCareerGoal);

    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(dialog.scrollable, isTrue);
    expect(dialog.backgroundColor, AppColors.softBackground);
    expect(
      dialog.shape,
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
      ),
    );
    expect(dialog.actionsAlignment, MainAxisAlignment.center);
    expect(dialog.actionsOverflowAlignment, OverflowBarAlignment.center);
    expect(dialog.actionsOverflowDirection, VerticalDirection.up);

    final icon = dialog.icon! as Icon;
    expect(icon.color, AppColors.tealText);
    expect(icon.size, 32);

    final title = tester.widget<Text>(find.text(_title));
    expect(title.textAlign, TextAlign.center);
    expect(
      title.style,
      TextStyle(
        color: AppColors.navyText,
        fontSize: AppFontSize.sectionTitle,
        fontWeight: FontWeight.w800,
      ),
    );

    final message = tester.widget<Text>(
      find.text(_messages[AnalysisUpdateReason.newCareerGoal]!),
    );
    expect(message.textAlign, TextAlign.center);
    expect(
      message.style,
      TextStyle(
        color: AppColors.secondaryText,
        fontSize: AppFontSize.body,
        height: 1.45,
      ),
    );

    // "Later" first, then the main button.
    final buttons = dialog.actions!.cast<TextButton>();
    expect(buttons, hasLength(2));
    final later = buttons[0].child! as Text;
    final main = buttons[1].child! as Text;
    expect(later.data, 'Later');
    expect(
      later.style,
      TextStyle(color: AppColors.secondaryText, fontWeight: FontWeight.w700),
    );
    expect(main.data, 'Go to AI Career Analysis');
    expect(
      main.style,
      TextStyle(color: AppColors.tealText, fontWeight: FontWeight.w800),
    );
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
