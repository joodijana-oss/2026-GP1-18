import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/constants/profile_options.dart';
import 'package:masra/screens/profile_setup_screen.dart';

// The back arrow at the top of Profile Setup. It is a button called "Back" on
// every step. On steps 2 and 3 it goes to the previous step. On step 1 there
// is no step before it, so it logs out: it asks first with the Log Out
// dialog, and Cancel keeps step 1 with everything entered. Confirm is never
// tapped. No Firebase app is needed: if sign-out were reached, the test
// would fail with "No Firebase App".

void _setSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Records what the app asks the phone to do. "SystemNavigator.pop" means
/// the app is closing.
List<String> _recordPlatformCalls(WidgetTester tester) {
  final calls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      calls.add(call.method);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}

// The background animation repeats, so pumpAndSettle would never end.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

final _university = ProfileOptions.universities.first;
final _degree = ProfileOptions.degrees.first;
final _major = ProfileOptions.majors.first;
final _status = ProfileOptions.graduationStatuses.first;
final _goalId = ProfileOptions.careerGoals.keys.first;
final _level = ProfileOptions.experienceLevels.first;

/// Opens Profile Setup with steps 1 and 2 filled in, and returns its state.
Future<dynamic> _pumpFilledSetup(WidgetTester tester) async {
  _setSurface(tester);
  await tester.pumpWidget(const MaterialApp(home: ProfileSetupScreen()));
  await _settle(tester);

  final dynamic state = tester.state(find.byType(ProfileSetupScreen));
  state.selectedUniversity = _university;
  state.selectedDegree = _degree;
  state.selectedMajor = _major;
  state.selectedGraduationStatus = _status;
  state.selectedCareerGoalId = _goalId;
  state.selectedExperienceLevel = _level;
  return state;
}

void _expectValuesKept(dynamic state) {
  expect(state.selectedUniversity, _university);
  expect(state.selectedDegree, _degree);
  expect(state.selectedMajor, _major);
  expect(state.selectedGraduationStatus, _status);
  expect(state.selectedCareerGoalId, _goalId);
  expect(state.selectedExperienceLevel, _level);
}

final _arrow = find.byTooltip('Back');
final _question = find.text('Are you sure you want to log out?');

Future<void> _tapArrow(WidgetTester tester) async {
  await tester.tap(_arrow);
  await _settle(tester);
}

void main() {
  testWidgets('the arrow is one button called Back', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpFilledSetup(tester);

    expect(_arrow, findsOneWidget);
    expect(
      tester.getSemantics(_arrow),
      isSemantics(isButton: true, tooltip: 'Back'),
    );

    semantics.dispose();
  });

  testWidgets('the arrow keeps its 42 dp box and has a 48 dp touch area', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpFilledSetup(tester);

    final button = find.ancestor(
      of: find.byIcon(Icons.arrow_back_rounded),
      matching: find.byType(IconButton),
    );
    final box = find.descendant(of: button, matching: find.byType(Material));

    // The box is where it was, 22 from the left and 8 from the top, and the
    // touch area reaches 3 past it on every side.
    expect(tester.getRect(box), const Rect.fromLTWH(22, 8, 42, 42));
    expect(tester.getRect(button), const Rect.fromLTWH(19, 5, 48, 48));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    // The step number did not move: still level with the box's centre and
    // 22 from the right edge (its pill adds 14 and a 1 dp border).
    final step = tester.getRect(find.text('Step 1 of 3'));
    expect(step.center.dy, 29);
    expect(step.right, 390 - 22 - 14 - 1);

    semantics.dispose();
  });

  testWidgets('step 1: the arrow asks first, and Cancel keeps step 1 and '
      'what was entered', (tester) async {
    final state = await _pumpFilledSetup(tester);

    await _tapArrow(tester);
    expect(find.text('Log Out'), findsOneWidget);
    expect(_question, findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await _settle(tester);

    expect(_question, findsNothing);
    expect(state.currentStep, 0);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    _expectValuesKept(state);
  });

  testWidgets('step 1: the phone\'s Back with the dialog open closes only '
      'the dialog', (tester) async {
    final calls = _recordPlatformCalls(tester);
    final state = await _pumpFilledSetup(tester);

    await _tapArrow(tester);
    expect(_question, findsOneWidget);

    await tester.binding.handlePopRoute();
    await _settle(tester);

    expect(_question, findsNothing);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    expect(state.currentStep, 0);
    _expectValuesKept(state);
  });

  testWidgets('step 2: the arrow goes to step 1 with no dialog', (
    tester,
  ) async {
    final state = await _pumpFilledSetup(tester);
    state.goToStep(1);
    await _settle(tester);
    expect(find.text('Step 2 of 3'), findsOneWidget);

    await _tapArrow(tester);

    expect(_question, findsNothing);
    expect(state.currentStep, 0);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    _expectValuesKept(state);
  });
}
