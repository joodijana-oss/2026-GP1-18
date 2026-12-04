import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masra/features/certifications/held_certifications.dart';
import 'package:masra/models/certification.dart';
import 'package:masra/services/certification_service.dart';
import 'package:masra/services/content_based_recommender.dart';

// Which certifications the CV already lists: the same certificate written
// a little differently is held, a different certificate that shares words
// is not.

Certification cert(
  String id,
  String name, {
  String shortName = '',
  String issuer = '',
  String examCode = '',
  String level = 'Beginner',
  List<String> paths = const ['network_engineer'],
  List<String> skills = const [],
}) {
  return Certification(
    id: id,
    name: name,
    shortName: shortName,
    issuer: issuer,
    examCode: examCode,
    level: level,
    category: 'Category',
    description: 'Description',
    descriptionAr: '',
    careerPaths: paths,
    skills: skills,
    officialUrl: 'https://example.com',
    verified: true,
    statusNote: '',
  );
}

/// A small catalogue with the pairs that are easy to mix up.
final List<Certification> small = [
  cert(
    'aws_saa',
    'AWS Certified Solutions Architect - Associate',
    shortName: 'AWS Solutions Architect Associate',
    issuer: 'AWS',
    examCode: 'SAA-C03',
  ),
  cert(
    'aws_sap',
    'AWS Certified Solutions Architect - Professional',
    shortName: 'AWS Solutions Architect Professional',
    issuer: 'AWS',
    examCode: 'SAP-C02',
  ),
  cert(
    'ccna',
    'Cisco Certified Network Associate',
    shortName: 'CCNA',
    issuer: 'Cisco',
    examCode: '200-301',
  ),
  cert(
    'ccna_security',
    'Cisco Certified Network Associate (CCNA) Security',
    shortName: 'CCNA Security',
    issuer: 'Cisco',
    examCode: '210-260',
  ),
  cert(
    'ccnp_security',
    'Cisco Certified Network Professional (CCNP) Security',
    shortName: 'CCNP Security',
    issuer: 'Cisco',
    examCode: '350-701',
  ),
  cert(
    'ccie_security',
    'Cisco Certified Internetwork Expert (CCIE) Security',
    shortName: 'CCIE Security',
    issuer: 'Cisco',
    examCode: '350-701',
  ),
  cert(
    'java_17',
    'Oracle Certified Professional: Java SE 17 Developer',
    shortName: 'OCP Java SE 17',
    issuer: 'Oracle',
    examCode: '1Z0-829',
  ),
  cert(
    'java_21',
    'Oracle Certified Professional: Java SE 21 Developer',
    shortName: 'OCP Java SE 21',
    issuer: 'Oracle',
    examCode: '1Z0-830',
  ),
  cert(
    'rwd',
    'freeCodeCamp Responsive Web Design Certification',
    shortName: 'fCC Responsive Web Design',
    issuer: 'freeCodeCamp',
  ),
  cert(
    'linux_plus',
    'CompTIA Linux+',
    shortName: 'Linux+',
    issuer: 'CompTIA',
    examCode: 'XK0-006',
  ),
  cert(
    'cloud_plus',
    'CompTIA Cloud+',
    shortName: 'Cloud+',
    issuer: 'CompTIA',
    examCode: 'CV0-004',
  ),
  cert(
    'terraform',
    'HashiCorp Certified: Terraform Associate (004)',
    shortName: 'Terraform Associate',
    issuer: 'HashiCorp (IBM)',
    examCode: '004',
  ),
  cert(
    'az_900',
    'Microsoft Certified: Azure Fundamentals',
    shortName: 'AZ-900',
    issuer: 'Microsoft',
    examCode: 'AZ-900',
  ),
  cert(
    'az_104',
    'Microsoft Certified: Azure Administrator Associate',
    shortName: 'AZ-104',
    issuer: 'Microsoft',
    examCode: 'AZ-104',
  ),
  cert(
    'ace',
    'Associate Cloud Engineer',
    shortName: 'Google Associate Cloud Engineer',
    issuer: 'Google Cloud',
  ),
  cert(
    'cissp',
    'Certified Information Systems Security Professional',
    shortName: 'CISSP',
    issuer: 'ISC2',
  ),
  cert(
    'google_da',
    'Google Data Analytics Professional Certificate',
    shortName: 'Google Data Analytics',
    issuer: 'Google (Coursera)',
  ),
  cert(
    'jse',
    'JSE - Certified Entry-Level JavaScript Programmer',
    shortName: 'JSE',
    issuer: 'JavaScript Institute (OpenEDG)',
    examCode: 'JSE-40-01',
  ),
  cert(
    'ceh',
    'Certified Ethical Hacker (CEH v13)',
    shortName: 'CEH',
    issuer: 'EC-Council',
    examCode: '312-50',
  ),
  cert(
    'itil_4',
    'ITIL 4 Foundation',
    shortName: 'ITIL 4 Foundation',
    issuer: 'PeopleCert (Axelos)',
  ),
  cert(
    'lfcs',
    'Linux Foundation Certified System Administrator',
    shortName: 'LFCS',
    issuer: 'Linux Foundation',
    examCode: 'LFCS',
  ),
  cert('zeta', 'Zeta Networking', issuer: 'Zeta'),
];

List<Certification> realCatalogue() => CertificationService.parseCsv(
  File('lib/assets/data/Masra_IT_Certifications.csv').readAsStringSync(),
);

void main() {
  final rule = HeldCertifications(small);

  /// The ids one CV line holds in the small catalogue.
  Set<String> held(String name, [String issuer = '']) => rule.idsIn([
    {'name': name, 'issuer': issuer, 'year': '2024'},
  ]);

  group('the same certificate, written a little differently', () {
    test('the issuer left out of the name', () {
      expect(held('Responsive Web Design Certification', 'freeCodeCamp'), {
        'rwd',
      });
      expect(held('Responsive Web Design Certification'), {'rwd'});
    });

    test('the issuer in front, behind or in brackets', () {
      expect(held('freeCodeCamp Responsive Web Design'), {'rwd'});
      expect(held('Responsive Web Design, freeCodeCamp'), {'rwd'});
      expect(held('Responsive Web Design (freeCodeCamp)'), {'rwd'});
    });

    test('Certificate for Certification, case and punctuation', () {
      expect(held('RESPONSIVE WEB DESIGN certificate', 'FreeCodeCamp'), {
        'rwd',
      });
      expect(held('Responsive-Web-Design: Certified', 'freecodecamp'), {'rwd'});
      expect(held('AWS Certified Solutions Architect – Associate', 'AWS'), {
        'aws_saa',
      });
    });

    test('the short name, alone or with the full name', () {
      expect(held('CCNA'), {'ccna'});
      expect(held('Cisco Certified Network Associate (CCNA)', 'Cisco'), {
        'ccna',
      });
      expect(held('Certified Entry-Level JavaScript Programmer'), {'jse'});
      expect(held('Certified Ethical Hacker'), {'ceh'});
    });

    test('the exam code added, or alone', () {
      expect(held('CompTIA Cloud+ (CV0-004)'), {'cloud_plus'});
      expect(held('AZ-900', 'Microsoft'), {'az_900'});
      expect(held('Cisco 200-301'), {'ccna'});
      expect(held('Exam 312-50 passed', 'EC-Council'), {'ceh'});
    });

    test('the issuer written another way', () {
      // The full name for the initials, and the other way round
      expect(held('Solutions Architect Associate', 'Amazon Web Services'), {
        'aws_saa',
      });
      expect(
        held('Solutions Architect Associate', 'Amazon Web Services (AWS)'),
        {'aws_saa'},
      );
      // One part of the catalogue's issuer
      expect(held('Google Data Analytics Certificate', 'Google'), {
        'google_da',
      });
      expect(held('Google Data Analytics', 'Coursera'), {'google_da'});
      expect(held('LFCS', 'The Linux Foundation'), {'lfcs'});
      // Digits and brackets in the issuer's name
      expect(held('CISSP', '(ISC)2'), {'cissp'});
      expect(held('(ISC)² CISSP'), {'cissp'});
      expect(held('ISC2 CISSP'), {'cissp'});
    });

    test('a version that is given and agrees, or is left out', () {
      expect(held('OCP Java SE 17', 'Oracle'), {'java_17'});
      expect(held('ITIL Foundation', 'PeopleCert'), {'itil_4'});
      expect(held('ITIL v4 Foundation', 'Axelos'), {'itil_4'});
      expect(held('CEH v13'), {'ceh'});
      expect(held('CEH'), {'ceh'});
    });
  });

  group('a different certificate that only looks similar', () {
    test('another level of the same family', () {
      expect(held('AWS Certified Solutions Architect - Professional', 'AWS'), {
        'aws_sap',
      });
      // No level: it is not known which of the two the user holds
      expect(held('AWS Certified Solutions Architect', 'AWS'), isEmpty);
      expect(held('AWS Solutions Architect'), isEmpty);
      // A level the catalogue does not have
      expect(
        held('AWS Certified Solutions Architect - Expert', 'AWS'),
        isEmpty,
      );
    });

    test('a longer name is another certificate', () {
      expect(held('CCNA Security'), {'ccna_security'});
      expect(held('CCNA Security', 'Cisco'), {'ccna_security'});
      expect(held('CCNA Wireless', 'Cisco'), isEmpty);
      expect(
        held('Linux Foundation Certified System Administrator Kubernetes'),
        isEmpty,
      );
    });

    test('another version', () {
      expect(
        held('Oracle Certified Professional: Java SE 17 Developer', 'Oracle'),
        {'java_17'},
      );
      expect(held('Oracle Certified Professional: Java SE 21 Developer'), {
        'java_21',
      });
      expect(
        held('Oracle Certified Professional: Java SE 11 Developer', 'Oracle'),
        isEmpty,
      );
      expect(held('ITIL v3 Foundation', 'Axelos'), isEmpty);
    });

    test('the same title from another issuer', () {
      expect(held('Responsive Web Design', 'Udemy'), isEmpty);
      expect(held('Cisco Certified Network Associate', 'Coursera'), isEmpty);
      // One shared word does not make two issuers the same
      expect(held('Associate Cloud Engineer', 'Alibaba Cloud'), isEmpty);
      expect(held('Associate Cloud Engineer', 'Google Cloud'), {'ace'});
      expect(
        held(
          'Linux Foundation Certified System Administrator',
          'Linux Professional Institute',
        ),
        isEmpty,
      );
    });

    test('an exam code that two certifications share', () {
      expect(held('350-701 SCOR', 'Cisco'), isEmpty);
      expect(held('Cisco 350-701'), isEmpty);
      expect(held('CCNP Security (350-701)', 'Cisco'), {'ccnp_security'});
    });

    test('a number alone is not an exam code', () {
      expect(held('004'), isEmpty);
      expect(held('200-301'), isEmpty);
      // "004" is the end of this code, not Terraform's exam
      expect(held('CV0-004'), {'cloud_plus'});
    });

    test('"+" is part of the name', () {
      expect(held('Linux'), isEmpty);
      expect(held('Linux', 'Linux Foundation'), isEmpty);
      expect(held('Linux+'), {'linux_plus'});
      expect(held('Linux Plus', 'CompTIA'), {'linux_plus'});
    });

    test('the issuer alone, or generic words alone', () {
      expect(held('Microsoft Certified'), isEmpty);
      expect(held('Microsoft Certified', 'Microsoft'), isEmpty);
      expect(held('Certification'), isEmpty);
      expect(held('Cisco'), isEmpty);
    });

    test('a line that fits two certifications hides neither', () {
      expect(
        held('Oracle Certified Professional Java SE Developer', 'Oracle'),
        isEmpty,
      );
      expect(held('OCP Java SE', 'Oracle'), isEmpty);
    });

    test('one word with no issuer anywhere is too little', () {
      expect(held('Networking'), isEmpty);
      expect(held('Networking', 'Zeta'), {'zeta'});
      expect(held('Zeta Networking'), {'zeta'});
    });
  });

  group('what the CV analysis can store', () {
    test('several certificates', () {
      expect(
        rule.idsIn([
          {'name': 'CCNA', 'issuer': 'Cisco', 'year': '2023'},
          {'name': 'Linux+ (XK0-006)', 'issuer': 'CompTIA'},
          {'name': 'First Aid', 'issuer': 'Red Crescent'},
        ]),
        {'ccna', 'linux_plus'},
      );
    });

    test('a plain text entry is a name with no issuer', () {
      expect(rule.idsIn(['CompTIA Linux+', 'CCNA']), {'linux_plus', 'ccna'});
    });

    test('an entry with no name hides nothing', () {
      expect(
        rule.idsIn([
          {'name': null, 'issuer': 'Cisco'},
        ]),
        isEmpty,
      );
      expect(
        rule.idsIn([
          {'issuer': 'Cisco'},
        ]),
        isEmpty,
      );
      expect(rule.idsIn([null]), isEmpty);
      expect(
        rule.idsIn([
          {'name': '', 'issuer': ''},
        ]),
        isEmpty,
      );
      expect(
        rule.idsIn([
          {'name': ' - ', 'issuer': 'Cisco'},
        ]),
        isEmpty,
      );
    });

    test('an entry with no issuer field', () {
      expect(
        rule.idsIn([
          {'name': 'CCNA'},
        ]),
        {'ccna'},
      );
      expect(
        rule.idsIn([
          {'name': 'CCNA', 'issuer': null},
        ]),
        {'ccna'},
      );
    });

    test('anything that is not a list hides nothing', () {
      expect(rule.idsIn(null), isEmpty);
      expect(rule.idsIn('CCNA'), isEmpty);
      expect(rule.idsIn({'name': 'CCNA'}), isEmpty);
      expect(rule.idsIn(const []), isEmpty);
    });

    test('a name in another script hides nothing; Latin words still count', () {
      expect(held('شهادة'), isEmpty);
      expect(held('شهادة CCNA'), {'ccna'});
      // An issuer in another script counts as no issuer
      expect(held('CCNA', 'سيسكو'), {'ccna'});
    });
  });

  group('the bundled catalogue', () {
    final catalogue = realCatalogue();
    final real = HeldCertifications(catalogue);

    test('is read whole', () {
      // A catalogue read wrongly gives no certification, and a check over
      // none passes.
      expect(catalogue.length, 294);
    });

    test('every name and short name hides its own certification only', () {
      var names = 0;
      final failures = <String>[];
      for (final item in catalogue) {
        final lines = <(String, String)>{
          for (final name in [item.name, item.shortName])
            if (name.trim().isNotEmpty) ...[(name, item.issuer), (name, '')],
        };
        for (final (name, issuer) in lines) {
          names++;
          final ids = real.idsOf(name, issuer);
          if (ids.length != 1 || ids.single != item.id) {
            failures.add('"$name" / "$issuer" of ${item.id}: $ids');
          }
        }
      }
      expect(failures, isEmpty);
      expect(names, greaterThan(2 * catalogue.length));
    });

    test('a name without its issuer, or with its exam code, is held', () {
      // The issuer left out of the name: in its own field, or not given
      expect(
        real.idsIn([
          {
            'name': 'Responsive Web Design Certification',
            'issuer': 'freeCodeCamp',
          },
        ]),
        {'freecodecamp_fcc_responsive_web_design'},
      );
      expect(
        real.idsIn([
          {'name': 'Responsive Web Design Certification'},
        ]),
        {'freecodecamp_fcc_responsive_web_design'},
      );
      expect(
        real.idsIn([
          {
            'name': 'Google Data Analytics Professional Certificate',
            'issuer': 'Google',
          },
          {
            'name': 'Microsoft Power BI Data Analyst Associate (PL-300)',
            'issuer': 'Microsoft',
          },
        ]),
        {'google_coursera_google_data_analytics', 'microsoft_pl_300'},
      );
    });

    test('an issuer that names part of the issuer does not say the rest', () {
      // "GitHub (Microsoft)", "Google (Coursera)" and "Meta (Coursera)":
      // the first word tells the certification apart from the others the
      // second one names, so the CV's issuer cannot stand in for it.
      expect(real.idsOf('Microsoft 365 Administration', 'Microsoft'), isEmpty);
      expect(real.idsOf('Microsoft Foundations', 'Microsoft'), isEmpty);
      expect(real.idsOf('Cybersecurity Certificate', 'Coursera'), isEmpty);
      expect(real.idsOf('Android Developer', 'Coursera'), isEmpty);
      // Said by the line, by the part the CV names or by the whole issuer
      expect(real.idsOf('GitHub Administration', 'Microsoft'), {
        'github_microsoft_github_administration',
      });
      expect(real.idsOf('Administration', 'GitHub'), {
        'github_microsoft_github_administration',
      });
      expect(real.idsOf('Administration', 'GitHub (Microsoft)'), {
        'github_microsoft_github_administration',
      });
      expect(real.idsOf('Google Cybersecurity Certificate', 'Coursera'), {
        'google_coursera_google_cybersecurity_certificate',
      });
    });

    test('names told apart only by their number need the number', () {
      // "AI-200", "AI-300" and "AI-901" are all "AI" and a number. The
      // line's other words are only part of one long name.
      expect(real.idsOf('AI Engineer Associate', 'Microsoft'), isEmpty);
      expect(real.idsOf('Microsoft Certified: AI Engineer Associate'), isEmpty);
      expect(real.idsOf('AI Operations'), isEmpty);
      expect(real.idsOf('AI Fundamentals'), isEmpty);
      // With the number, or with the whole long name
      expect(real.idsOf('AI-300', 'Microsoft'), {'microsoft_ai_300'});
      expect(
        real.idsOf(
          'Machine Learning Operations Engineer Associate',
          'Microsoft',
        ),
        {'microsoft_ai_300'},
      );
      expect(real.idsOf('LPIC-1'), {'linux_professional_institute_lpi_lpic_1'});
      expect(real.idsOf('LPIC'), isEmpty);
    });

    test('the development list: no wrong hide, and the known misses', () {
      final list = jsonDecode(
        File('test/fixtures/held_certifications/dev.json').readAsStringSync(),
      ) as Map;
      final entries = (list['entries'] as List).cast<Map>();
      expect(entries.length, 462);
      var missed = 0;
      final wrong = <String>[];
      for (final entry in entries) {
        final ids = real.idsIn([entry]);
        final own = entry['id'] as String;
        if (entry['kind'] == 'same' && !ids.contains(own)) missed++;
        final others = ids.difference({own});
        if (others.isNotEmpty) wrong.add('${entry['name']}: $others');
      }
      expect(wrong, isEmpty);
      // Spellings the rule does not follow ("Centre", "ML", a level word
      // left out, an issuer under another name). Each one shows a
      // certification the user holds; none hides one they do not hold.
      expect(missed, 22);
    });
  });

  group('the rule is kept per catalogue list', () {
    test('the same list gives the same rule', () {
      final list = [...small];
      expect(
        identical(HeldCertifications.of(list), HeldCertifications.of(list)),
        isTrue,
      );
    });

    test('a list whose certifications changed is read again', () {
      final list = [small[2], small[9]];
      final before = HeldCertifications.of(list);
      expect(before.idsOf('CCNA'), {'ccna'});
      expect(before.idsOf('CISSP'), isEmpty);

      list[0] = small[15];
      final after = HeldCertifications.of(list);
      expect(identical(before, after), isFalse);
      expect(after.idsOf('CCNA'), isEmpty);
      expect(after.idsOf('CISSP'), {'cissp'});
    });
  });

  group('recommendCertificationsNotHeld', () {
    const recommender = ContentBasedRecommender();
    final catalogue = realCatalogue();
    final paths = {for (final c in catalogue) ...c.careerPaths}.toList()
      ..sort();
    const levels = [null, 'Beginner', 'Intermediate', 'Advanced'];

    List<Certification> onPath(String path) => [
      for (final c in catalogue)
        if (c.careerPaths.contains(path)) c,
    ];

    /// An analysis for [path] whose gaps and skills are skills of that
    /// path's certifications, so both lists of the result are filled.
    Map<String, dynamic> analysisFor(
      String path, {
      List<Map<String, dynamic>> certifications = const [],
    }) {
      final skills = {for (final c in onPath(path)) ...c.skills}.toList();
      return {
        'careerGoalId': path,
        'skillGaps': skills.take(6).toList(),
        'currentSkills': skills.skip(6).take(6).toList(),
        'certifications': certifications,
      };
    }

    List<String> ids(List<CertificationMatch> matches) => [
      for (final m in matches) m.certification.id,
    ];

    void expectSame(
      CertificationRecommendations actual,
      CertificationRecommendations expected, {
      Set<String> without = const {},
    }) {
      List<CertificationMatch> kept(List<CertificationMatch> matches) => [
        for (final m in matches)
          if (!without.contains(m.certification.id)) m,
      ];
      expect(ids(actual.matched), ids(kept(expected.matched)));
      expect(ids(actual.others), ids(kept(expected.others)));
      expect(
        [for (final m in actual.ranked) m.matchedSkills],
        [for (final m in kept(expected.ranked)) m.matchedSkills],
      );
      expect(
        [for (final m in actual.ranked) m.levelFits],
        [for (final m in kept(expected.ranked)) m.levelFits],
      );
      expect(actual.goal, expected.goal);
      expect(actual.careerGoalId, expected.careerGoalId);
      expect(actual.targetSkills, expected.targetSkills);
    }

    test('with nothing held the list is the recommender\'s own', () {
      var lists = 0;
      for (final path in paths) {
        for (final goal in CertificationGoal.values) {
          for (final level in levels) {
            for (final certifications in [
              const <Map<String, dynamic>>[],
              // A certificate that is not in the catalogue
              [
                {'name': 'First Aid at Work', 'issuer': 'Red Crescent'},
              ],
            ]) {
              final analysis = analysisFor(
                path,
                certifications: certifications,
              );
              final expected = recommender.recommendCertifications(
                analysis: analysis,
                certifications: catalogue,
                experienceLevel: level,
                goal: goal,
              );
              final actual = recommendCertificationsNotHeld(
                recommender,
                analysis: analysis,
                certifications: catalogue,
                experienceLevel: level,
                goal: goal,
              );
              expectSame(actual, expected);
              expect(actual.hiddenOwned, 0);
              expect(actual.total, onPath(path).length);
              lists++;
            }
          }
        }
      }
      expect(paths.length, greaterThan(20));
      expect(lists, paths.length * 2 * levels.length * 2);
    });

    test('with one held the others keep their order', () {
      var lists = 0;
      for (final path in paths) {
        final base = analysisFor(path);
        for (final goal in CertificationGoal.values) {
          for (final level in levels) {
            final all = recommender.recommendCertifications(
              analysis: base,
              certifications: catalogue,
              experienceLevel: level,
              goal: goal,
            );
            // The first three of the list and the last one
            final picks = {...all.ranked.take(3), all.ranked.last};
            for (final pick in picks) {
              final c = pick.certification;
              final actual = recommendCertificationsNotHeld(
                recommender,
                analysis: analysisFor(
                  path,
                  certifications: [
                    {'name': c.name, 'issuer': c.issuer},
                  ],
                ),
                certifications: catalogue,
                experienceLevel: level,
                goal: goal,
              );
              expectSame(actual, all, without: {c.id});
              expect(actual.hiddenOwned, 1);
              expect(actual.total, all.total - 1);
              lists++;
            }
          }
        }
      }
      expect(lists, greaterThan(paths.length * 2 * levels.length * 3));
    });

    test('the note counts held certifications of the career goal only', () {
      final path = paths.first;
      final other = catalogue.firstWhere((c) => !c.careerPaths.contains(path));
      final own = onPath(path).first;
      final analysis = analysisFor(
        path,
        certifications: [
          {'name': other.name, 'issuer': other.issuer},
        ],
      );
      final onlyOther = recommendCertificationsNotHeld(
        recommender,
        analysis: analysis,
        certifications: catalogue,
      );
      expect(onlyOther.hiddenOwned, 0);
      expect(onlyOther.total, onPath(path).length);

      final both = recommendCertificationsNotHeld(
        recommender,
        analysis: analysisFor(
          path,
          certifications: [
            {'name': other.name, 'issuer': other.issuer},
            {'name': own.name, 'issuer': own.issuer},
          ],
        ),
        certifications: catalogue,
      );
      expect(both.hiddenOwned, 1);
      expect(ids(both.ranked), isNot(contains(own.id)));
    });

    test('a certificate listed without its issuer is hidden and counted', () {
      final rwd = catalogue.firstWhere(
        (c) => c.id == 'freecodecamp_fcc_responsive_web_design',
      );
      final path = rwd.careerPaths.first;
      final analysis = analysisFor(
        path,
        certifications: [
          {'name': 'Responsive Web Design Certification', 'issuer': ''},
        ],
      );
      // The recommender's own name comparison does not find it
      final before = recommender.recommendCertifications(
        analysis: analysis,
        certifications: catalogue,
      );
      expect(ids(before.ranked), contains(rwd.id));
      expect(before.hiddenOwned, 0);

      for (final goal in CertificationGoal.values) {
        final after = recommendCertificationsNotHeld(
          recommender,
          analysis: analysis,
          certifications: catalogue,
          goal: goal,
        );
        expect(ids(after.ranked), isNot(contains(rwd.id)));
        expect(after.hiddenOwned, 1);
      }
    });

    test('only the rule decides: another version stays in the list', () {
      final java17 = catalogue.firstWhere(
        (c) => c.id == 'oracle_ocp_java_se_17',
      );
      final java21 = catalogue.firstWhere(
        (c) => c.id == 'oracle_ocp_java_se_21',
      );
      final path = java17.careerPaths.firstWhere(java21.careerPaths.contains);
      final analysis = analysisFor(
        path,
        certifications: [
          {'name': java17.name, 'issuer': java17.issuer},
        ],
      );
      // The recommender's own name comparison drops the version and
      // hides both
      final before = recommender.recommendCertifications(
        analysis: analysis,
        certifications: catalogue,
      );
      expect(before.hiddenOwned, 2);

      final after = recommendCertificationsNotHeld(
        recommender,
        analysis: analysis,
        certifications: catalogue,
      );
      expect(after.hiddenOwned, 1);
      expect(ids(after.ranked), contains(java21.id));
      expect(ids(after.ranked), isNot(contains(java17.id)));
    });

    test('no career goal: nothing is listed and nothing counted', () {
      final result = recommendCertificationsNotHeld(
        recommender,
        analysis: {
          'skillGaps': ['SQL'],
          'certifications': [
            {'name': 'CCNA', 'issuer': 'Cisco'},
          ],
        },
        certifications: small,
      );
      expect(result.isEmpty, isTrue);
      expect(result.hiddenOwned, 0);
    });
  });
}
