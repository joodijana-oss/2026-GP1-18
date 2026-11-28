import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/community/community_screen.dart';
import 'package:masra/screens/explore_screen.dart';
import 'package:masra/screens/home_screen.dart';
import 'package:masra/widgets/feature_placeholder.dart';

// The bottom bar follows one rule on every page that draws it: the selected
// tab's icon is filled, the others are outlined. The bar is three separate
// copies (Home, Explore and Profile), so each one is checked. Profile needs
// a Firebase app, so its source text is checked.

/// The icon of the bar tab called [label] on the page shown now.
IconData? _tabIcon(WidgetTester tester, String label) {
  final page = tester.widget<Scaffold>(
    find.byWidgetPredicate(
      (widget) => widget is Scaffold && widget.bottomNavigationBar != null,
    ),
  );
  final tab = find.ancestor(
    of: find.descendant(
      of: find.byWidget(page.bottomNavigationBar!),
      matching: find.text(label),
    ),
    matching: find.byType(InkWell),
  );
  return tester
      .widget<Icon>(find.descendant(of: tab, matching: find.byType(Icon)))
      .icon;
}

Map<String, IconData?> _barIcons(WidgetTester tester) => {
  for (final label in ['Home', 'Explore', 'Community', 'Profile'])
    label: _tabIcon(tester, label),
};

/// The source of the method that starts with [signature] in [path], up to
/// the first line that is only "  }".
String _method(String path, String signature) {
  final source = File(path).readAsStringSync();
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: signature);
  final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
  return source.substring(start, end);
}

void _setSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('Home: only the Home icon is filled', (tester) async {
    _setSurface(tester);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    // Home's background animation repeats, so pumpAndSettle would never end.
    await tester.pump(const Duration(seconds: 2));

    expect(_barIcons(tester), {
      'Home': Icons.home_rounded,
      'Explore': Icons.explore_outlined,
      'Community': Icons.people_outline_rounded,
      'Profile': Icons.person_outline_rounded,
    });
  });

  testWidgets('Explore: only the Explore icon is filled', (tester) async {
    _setSurface(tester);
    await tester.pumpWidget(const MaterialApp(home: ExploreScreen()));
    await tester.pump(const Duration(seconds: 1));

    expect(_barIcons(tester), {
      'Home': Icons.home_outlined,
      'Explore': Icons.explore_rounded,
      'Community': Icons.people_outline_rounded,
      'Profile': Icons.person_outline_rounded,
    });
  });

  test('Profile: only the Profile icon is filled', () {
    final bar = _method(
      'lib/screens/profile_screen.dart',
      'Widget _buildBottomNavigation(',
    );
    expect(bar, contains('Icons.home_outlined'));
    expect(bar, contains('Icons.explore_outlined'));
    expect(bar, contains('Icons.people_outline_rounded'));
    expect(bar, contains('Icons.person_rounded'));
    expect(bar, isNot(contains('Icons.home_rounded')));
    expect(bar, isNot(contains('groups_2')));
  });

  testWidgets('Community shows the same icon on its page as in the bar', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CommunityScreen()));
    await tester.pump();

    expect(
      tester.widget<ComingSoonMessage>(find.byType(ComingSoonMessage)).icon,
      Icons.people_outline_rounded,
    );
  });

  test('the bar is still only on Home, Explore and Profile, and the old '
      'Community icon is gone', () {
    // A new page with the bar must follow the same rule and be added here.
    final pagesWithBar = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      final source = file.readAsStringSync();
      // It looks filled next to the outlined icons.
      expect(source, isNot(contains('groups_2_outlined')), reason: path);
      if (source.contains('bottomNavigationBar:')) pagesWithBar.add(path);
    }
    pagesWithBar.sort();
    expect(pagesWithBar, [
      'lib/screens/explore_screen.dart',
      'lib/screens/home_screen.dart',
      'lib/screens/profile_screen.dart',
    ]);
  });
}
