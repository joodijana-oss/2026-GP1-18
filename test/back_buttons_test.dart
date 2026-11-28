import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/certifications/certification_details_screen.dart';
import 'package:masra/features/opportunities/opportunity_details_screen.dart';
import 'package:masra/models/certification.dart';
import 'package:masra/models/opportunity.dart';
import 'package:masra/services/opportunity_recommender.dart';
import 'package:masra/theme/app_theme.dart';

// The back arrow on the feature screens is a 48 dp button called "Back", as
// on Certification Recommender, and the arrow, the title and the page stay
// where they were. Every part of the 48 dp area takes a tap. The two detail
// screens only take data, so they are pumped on a Pixel 8 surface with
// Roboto loaded as Arial, the app's font. AI Career Analysis, CV Improvement
// and Opportunity Radar need Firebase, so their source text is checked
// instead, with Certification Recommender, whose header they copy.

/// Loads Roboto as Arial, as test/onboarding_screen_test.dart does, so the
/// header is measured with the real font instead of the square test font.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    fail(
      'FLUTTER_ROOT is not set, so Roboto cannot be found. '
      'Run this file with "flutter test".',
    );
  }
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Arial');
  for (final name in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
  ]) {
    final file = File('$dir/$name');
    if (!file.existsSync()) {
      fail(
        '${file.path} is missing, so the page would be measured with the '
        'square test font instead of Roboto.',
      );
    }
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

final _opportunity = Opportunity(
  id: 'o1',
  source: 'coursera',
  provider: '',
  type: 'Course',
  title: 'Data Basics',
  description: 'Description',
  objectives: const [],
  requirements: const [],
  field: 'Field',
  location: 'Online',
  isFree: true,
  price: '',
  duration: '',
  url: 'https://example.com',
  skills: const ['SQL'],
  careerPathIds: const ['data_analyst'],
  startDate: null,
  endDate: null,
  registrationDeadline: null,
);

const _certification = Certification(
  id: 'c1',
  name: 'Data Certificate',
  shortName: '',
  issuer: 'Issuer',
  examCode: '',
  level: 'Beginner',
  category: 'Category',
  description: 'Description',
  descriptionAr: '',
  careerPaths: ['data_analyst'],
  skills: ['SQL'],
  officialUrl: 'https://example.com',
  verified: true,
  statusNote: '',
);

/// A page with an "Open" button that pushes [screen].
Widget _launcher(Widget screen) {
  return MaterialApp(
    theme: AppTheme.current,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => screen),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

/// Opens [screen] from the launcher and checks its back button. [title] is
/// the header title and [firstText] the first text of the page under it.
Future<void> _expectBackButton(
  WidgetTester tester,
  Widget screen, {
  required String title,
  required String firstText,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final semantics = tester.ensureSemantics();

  await tester.pumpWidget(_launcher(screen));
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  expect(find.text('Open'), findsNothing);

  final back = find.byTooltip('Back');
  expect(back, findsOneWidget);
  final button = find.ancestor(of: back, matching: find.byType(IconButton));
  expect(tester.getSize(button), const Size(48, 48));
  expect(
    tester.getSemantics(button),
    isSemantics(isButton: true, tooltip: 'Back', hasTapAction: true),
  );

  // Measured before the change: the arrow at (20, 20), lined up with the
  // cards below, the title 16 from the top and the page text at 120.
  final arrow = tester.getTopLeft(
    find.byIcon(Icons.arrow_back_ios_new_rounded),
  );
  expect(arrow.dx, moreOrLessEquals(20, epsilon: 1));
  expect(arrow.dy, moreOrLessEquals(20, epsilon: 1));
  expect(
    tester.getTopLeft(find.text(title)).dy,
    moreOrLessEquals(16, epsilon: 1),
  );
  expect(
    tester.getTopLeft(find.text(firstText).first).dy,
    moreOrLessEquals(120, epsilon: 1),
  );

  // Taps 2 dp inside each edge of the 48 dp area also go back. When the
  // button was moved left with Transform.translate, its left 13.5 dp were
  // outside the page and missed taps.
  final box = tester.getRect(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.text('Open'), findsOneWidget);

  for (final (edge, point) in [
    ('left', Offset(box.left + 2, box.center.dy)),
    ('right', Offset(box.right - 2, box.center.dy)),
    ('top', Offset(box.center.dx, box.top + 2)),
    ('bottom', Offset(box.center.dx, box.bottom - 2)),
  ]) {
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget, reason: 'a tap near the $edge');
  }
  semantics.dispose();
}

/// The body of `Widget _buildHeader()` in [path].
String _header(String path) {
  final source = File(path).readAsStringSync();
  final start = source.indexOf('Widget _buildHeader() {');
  expect(start, isNot(-1), reason: path);
  final end = source.indexOf('\n  }', start);
  return source.substring(start, end);
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('Opportunity Details has a 48 dp Back button', (tester) async {
    await _expectBackButton(
      tester,
      OpportunityDetailsScreen(
        match: OpportunityMatch(
          opportunity: _opportunity,
          gapSkills: const ['SQL'],
          currentSkills: const [],
          goalRelated: true,
          score: 0.5,
        ),
        careerGoalName: 'Data Analyst',
      ),
      title: 'Opportunity Details',
      firstText: 'Data Basics',
    );
  });

  testWidgets('Certification Details has a 48 dp Back button', (tester) async {
    await _expectBackButton(
      tester,
      const CertificationDetailsScreen(
        certification: _certification,
        matchedSkills: ['SQL'],
        levelFits: true,
        careerName: 'Data Analyst',
      ),
      title: 'Certification Details',
      firstText: 'Data Certificate',
    );
  });

  test('the other screens use the same Back button', () {
    for (final path in [
      'lib/features/career_analysis/career_analysis_screen.dart',
      'lib/features/cv_improvement/cv_improvement_screen.dart',
      'lib/features/opportunities/opportunities_screen.dart',
      'lib/features/certifications/certifications_screen.dart',
    ]) {
      final header = _header(path);
      expect(header, contains('IconButton('), reason: path);
      expect(header, contains("tooltip: 'Back'"), reason: path);
      expect(header, isNot(contains('GestureDetector(')), reason: path);
      // The header starts 13.5 left of the page, instead of the button being
      // moved there, so the whole touch area takes taps, and the title keeps
      // its place 13.5 after it.
      expect(header, isNot(contains('Transform.translate')), reason: path);
      expect(header, contains('SizedBox(width: 13.5)'), reason: path);
      final source = File(path).readAsStringSync();
      expect(
        source,
        contains(RegExp(r'fromLTRB\(\s*6\.5,\s*6\.5,')),
        reason: path,
      );
    }
  });
}
