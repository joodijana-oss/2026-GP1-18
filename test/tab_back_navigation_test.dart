import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/screens/explore_screen.dart';
import 'package:masra/screens/home_screen.dart';

// The phone's back button on the bottom tabs. Explore opened from the tabs is
// the only page, so back used to close the app; now it goes to Home. Home is
// not changed, so back on Home still closes the app. The Profile page cannot
// be built without Firebase, so only its source is checked here and the rest
// is checked on the emulator.

void _setSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 2600);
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

// Home's background animation repeats, so pumpAndSettle would never end.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settle(tester);
}

/// A plain first page with a button that opens Explore on top of it.
class _Launcher extends StatelessWidget {
  const _Launcher();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ExploreScreen()),
          ),
          child: const Text('Open Explore'),
        ),
      ),
    );
  }
}

Future<void> _pumpExploreAlone(WidgetTester tester) async {
  _setSurface(tester);
  await tester.pumpWidget(const MaterialApp(home: ExploreScreen()));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pumpExploreOverLauncher(WidgetTester tester) async {
  _setSurface(tester);
  await tester.pumpWidget(const MaterialApp(home: _Launcher()));
  await tester.tap(find.text('Open Explore'));
  await _settle(tester);
  expect(find.byType(ExploreScreen), findsOneWidget);
}

bool _popGestureEnabled(WidgetTester tester) =>
    (ModalRoute.of(tester.element(find.byType(ExploreScreen)))!
            as PageRoute<dynamic>)
        .popGestureEnabled;

bool _canPop(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator)).canPop();

void main() {
  group('Explore opened from the bottom tabs (the only page)', () {
    testWidgets('back goes to Home instead of closing the app',
        (tester) async {
      final calls = _recordPlatformCalls(tester);
      await _pumpExploreAlone(tester);

      await _pressBack(tester);

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(calls, isNot(contains('SystemNavigator.pop')));

      // Home took Explore's place: one Home and nothing under it.
      expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
      expect(find.byType(ExploreScreen, skipOffstage: false), findsNothing);
      expect(_canPop(tester), isFalse);
    });

    testWidgets('back on that Home is not caught, so the app closes',
        (tester) async {
      final calls = _recordPlatformCalls(tester);
      await _pumpExploreAlone(tester);

      await _pressBack(tester);
      expect(calls, isNot(contains('SystemNavigator.pop')));

      await _pressBack(tester);
      expect(calls, contains('SystemNavigator.pop'));
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('the Home tab opens one Home', (tester) async {
      await _pumpExploreAlone(tester);

      await tester.tap(find.text('Home'));
      await _settle(tester);

      expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
      expect(find.byType(ExploreScreen, skipOffstage: false), findsNothing);
      expect(_canPop(tester), isFalse);
    });

    testWidgets('the back-swipe preview is off, because back is caught',
        (tester) async {
      await _pumpExploreAlone(tester);

      expect(_popGestureEnabled(tester), isFalse);
    });
  });

  group('Home', () {
    testWidgets('back is not caught, so the app closes', (tester) async {
      _setSurface(tester);
      final calls = _recordPlatformCalls(tester);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pump(const Duration(seconds: 2));

      await _pressBack(tester);

      expect(calls, contains('SystemNavigator.pop'));
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  group('Explore with a page underneath', () {
    testWidgets('back returns to that page and builds no Home',
        (tester) async {
      final calls = _recordPlatformCalls(tester);
      await _pumpExploreOverLauncher(tester);

      await _pressBack(tester);

      expect(find.text('Open Explore'), findsOneWidget);
      expect(find.byType(ExploreScreen, skipOffstage: false), findsNothing);
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      expect(calls, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('the Home tab returns to that page, not to a second one',
        (tester) async {
      await _pumpExploreOverLauncher(tester);

      await tester.tap(find.text('Home'));
      await _settle(tester);

      expect(find.text('Open Explore'), findsOneWidget);
      expect(find.byType(ExploreScreen, skipOffstage: false), findsNothing);
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      expect(_canPop(tester), isFalse);
    });

    testWidgets('the back-swipe preview stays on', (tester) async {
      await _pumpExploreOverLauncher(tester);

      expect(_popGestureEnabled(tester), isTrue);
    });
  });

  group('Profile (cannot be built without Firebase, so its source is read)',
      () {
    final source = File('lib/screens/profile_screen.dart')
        .readAsStringSync()
        .replaceAll('\r', '')
        .replaceAll(RegExp(r'\n\s*\n'), '\n');

    test('back is caught only when Profile is the only page', () {
      expect(
        source,
        contains('canPop: ModalRoute.canPopOf(context) ?? false,'),
      );
      expect(source, contains('if (!didPop) _goHome();'));
    });

    test('going Home returns to the Home underneath when there is one', () {
      final start = source.indexOf('void _goHome() {');
      final end = source.indexOf('void _openExplore() {');
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      final goHome = source.substring(start, end);

      expect(goHome, contains('if (navigator.canPop()) {'));
      expect(goHome, contains('navigator.popUntil((route) => route.isFirst);'));
      expect(goHome, contains('navigator.pushReplacement('));
    });
  });
}
