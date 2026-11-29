import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/constants/profile_options.dart';
import 'package:masra/screens/profile_setup_screen.dart';

// The phone's back button in Profile Setup. The three steps are one page, so
// back used to close the app on every step. On steps 2 and 3 it now goes to
// the previous step and keeps what was entered. On step 1 it works as before.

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

Future<void> _pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settle(tester);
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

Future<void> _goToStep(WidgetTester tester, dynamic state, int step) async {
  state.goToStep(step);
  await _settle(tester);
  expect(state.currentStep, step);
}

void _expectValuesKept(dynamic state) {
  expect(state.selectedUniversity, _university);
  expect(state.selectedDegree, _degree);
  expect(state.selectedMajor, _major);
  expect(state.selectedGraduationStatus, _status);
  expect(state.selectedCareerGoalId, _goalId);
  expect(state.selectedExperienceLevel, _level);
}

void main() {
  testWidgets('step 2: back goes to step 1 and keeps what was entered',
      (tester) async {
    final calls = _recordPlatformCalls(tester);
    final state = await _pumpFilledSetup(tester);
    await _goToStep(tester, state, 1);
    expect(find.text('Step 2 of 3'), findsOneWidget);

    await _pressBack(tester);

    expect(state.currentStep, 0);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    _expectValuesKept(state);
    // The fields on step 1 show the values again.
    expect(find.text(_university), findsOneWidget);
    expect(find.text(_degree), findsOneWidget);
    expect(find.text(_major), findsOneWidget);
  });

  testWidgets('step 3: back goes to step 2 and keeps what was entered',
      (tester) async {
    final calls = _recordPlatformCalls(tester);
    final state = await _pumpFilledSetup(tester);
    await _goToStep(tester, state, 2);
    expect(find.text('Step 3 of 3'), findsOneWidget);

    await _pressBack(tester);

    expect(state.currentStep, 1);
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    _expectValuesKept(state);
    // The field on step 2 shows the value again.
    expect(find.text(_level), findsOneWidget);
  });

  testWidgets('step 3 to step 1 takes two presses, then back closes the app',
      (tester) async {
    final calls = _recordPlatformCalls(tester);
    final state = await _pumpFilledSetup(tester);
    await _goToStep(tester, state, 2);

    await _pressBack(tester);
    await _pressBack(tester);
    expect(state.currentStep, 0);
    expect(calls, isNot(contains('SystemNavigator.pop')));

    await _pressBack(tester);
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('step 1: back is not caught, so the app closes as before',
      (tester) async {
    final calls = _recordPlatformCalls(tester);
    final state = await _pumpFilledSetup(tester);

    await _pressBack(tester);

    expect(calls, contains('SystemNavigator.pop'));
    expect(state.currentStep, 0);
  });

  testWidgets('step 3 while saving: back does nothing', (tester) async {
    final calls = _recordPlatformCalls(tester);
    final state = await _pumpFilledSetup(tester);
    await _goToStep(tester, state, 2);
    state.isSaving = true;

    await _pressBack(tester);

    expect(state.currentStep, 2);
    expect(calls, isNot(contains('SystemNavigator.pop')));
  });
}
