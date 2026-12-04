import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masra/services/career_analysis_pipeline.dart';
import 'package:masra/services/user_service.dart';

// Replacing the CV or changing the career goal removes the results made from
// the old one, in the same save. What each save writes is decided by pure
// rules, tested with real data in saved_results_test.dart. Profile and the
// Firestore calls need a Firebase app, so the code that applies those rules
// is checked in the source text, in its exact form: a negated condition, a
// swapped argument or a step in the wrong place fails. The checks ignore
// comments, line breaks, spacing and trailing commas.

const _profile = 'lib/screens/profile_screen.dart';
const _userService = 'lib/services/user_service.dart';
const _careerAnalysis =
    'lib/features/career_analysis/career_analysis_screen.dart';

/// The fields the database accepts in an update of users/{uid} (the
/// userFields list of its rules). Any other key makes it refuse the save.
const _userFields = {
  'fullName',
  'email',
  'profileCompleted',
  'university',
  'degree',
  'major',
  'graduationStatus',
  'graduationYear',
  'graduationMonth',
  'careerGoalId',
  'experienceLevel',
  'cv',
  'createdAt',
  'updatedAt',
};

String _read(String path) => File(path).readAsStringSync();

/// The source of the method that starts with [signature] in [path], up to
/// the first line that is only "  }".
String _method(String path, String signature) {
  final source = _read(path);
  final start = source.indexOf(signature);
  expect(start, isNot(-1), reason: signature);
  final end = source.indexOf(RegExp(r'\n  \}\r?\n'), start);
  expect(end, isNot(-1), reason: signature);
  return source.substring(start, end);
}

/// [source] without comments, line breaks, spacing next to symbols or
/// trailing commas, so a check finds the code however it is formatted.
/// Use it on both sides of a check.
String _code(String source) => source
    .replaceAll(RegExp(r'(^|\s)//[^\n]*', multiLine: true), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(
      RegExp(r' ?([(){}\[\],;.?:!=<>&|+\-*/]) ?'),
      (match) => match[1]!,
    )
    .replaceAll(RegExp(r',(?=[)}\]])'), '')
    .trim();

/// [source] with adjacent string literals joined ('a' 'b' is 'ab'), so a
/// text is found however it is wrapped.
String _joinLiterals(String source) =>
    source.replaceAll(RegExp(r"'\s*'"), '');

int _count(String text, String part) => part.allMatches(text).length;

/// The keys of the map written by "tx.update(_userDoc, {...})" in [method]
/// (the map's own keys, not those of a map inside it).
Set<String> _userDocUpdateKeys(String method) {
  const call = 'tx.update(_userDoc, {';
  expect(_count(method, call), 1);
  final open = method.indexOf(call) + call.length - 1;

  // The map ends at the brace that closes the first one.
  var depth = 0;
  var end = -1;
  final topLevel = StringBuffer();
  for (var i = open; i < method.length; i++) {
    final char = method[i];
    if (char == '}') depth--;
    if (depth == 0 && i > open) {
      end = i;
      break;
    }
    if (depth == 1) topLevel.write(char);
    if (char == '{') depth++;
  }
  expect(end, isNot(-1));

  return RegExp(r"'(\w+)'\s*:")
      .allMatches(topLevel.toString())
      .map((match) => match.group(1)!)
      .toSet();
}

void main() {
  test('the checks ignore formatting but not the code', () {
    expect(
      _code('if (cleared &&\n    mounted) {\n  // a comment\n  go(a, b,);\n}'),
      _code('if (cleared && mounted) { go(a, b); }'),
    );
    expect(
      _code('if (!SavedResults.same(a, b)) {'),
      isNot(_code('if (SavedResults.same(a, b)) {')),
    );
    expect(_code('x ? analysis : null'), isNot(_code('x ? null : analysis')));
    expect(_joinLiterals("'Run AI '\n      'Career Analysis.'"),
        "'Run AI Career Analysis.'");
  });

  group('Profile, replacing the CV', () {
    test('the CV and the removal of its results are one save', () {
      final replace =
          _code(_method(_profile, 'Future<void> _replaceCv() async {'));

      expect(replace, contains(_code('_userService.replaceCv(')));
      expect(replace, isNot(contains('_userService.saveCv(')));
      expect(
        replace,
        contains(_code("'Could not replace your CV. Please try again.'")),
      );
    });

    test('leaving Profile while the CV is saved: nothing touches the '
        'closed page', () {
      final replace =
          _code(_method(_profile, 'Future<void> _replaceCv() async {'));

      final save = replace.indexOf(_code('_userService.replaceCv('));
      final show = replace.indexOf(_code('await _showReplacedCv(cleared);'));
      expect(save, isNot(-1));
      expect(show, greaterThan(save));

      // Right after the save, before anything else, the page is checked.
      expect(
        replace.substring(save, show),
        endsWith(_code(
          'whenLate: (removed) { if (mounted) _showReplacedCv(removed); }, '
          '); if (!mounted) return;',
        )),
      );
    });

    test('a save that lands after the time limit is shown, if Profile is '
        'still open', () {
      final replace =
          _code(_method(_profile, 'Future<void> _replaceCv() async {'));

      expect(
        replace,
        contains(_code(
          'whenLate: (removed) { if (mounted) _showReplacedCv(removed); }',
        )),
      );
      // After an error the page shows what is saved now.
      expect(replace, contains(_code('if (mounted) _loadProfile(silent: true);')));
    });

    test('the page reloads in place, the dialog shows only when results were '
        'removed, and the success message comes after it', () {
      final replace =
          _code(_method(_profile, 'Future<void> _replaceCv() async {'));
      final shown = _code(_method(
        _profile,
        'Future<void> _showReplacedCv(bool cleared) async {',
      ));

      // In place: the full-page loader would jump to the top twice.
      expect(replace, isNot(contains('_loadProfile()')));
      expect(shown, isNot(contains('_loadProfile()')));

      expect(
        shown,
        startsWith(_code(
          'Future<void> _showReplacedCv(bool cleared) async { '
          'await _loadProfile(silent: true); if (!mounted) return;',
        )),
      );
      expect(
        shown,
        contains(_code(
          'var wentToAnalysis = false; '
          'if (cleared) { '
          'wentToAnalysis = await showAnalysisUpdatePrompt(context, '
          'reason: AnalysisUpdateReason.newCv); '
          'if (!mounted) return; '
          '} '
          "if (!wentToAnalysis) { _showMessage('Your CV has been replaced "
          "successfully.'); } "
          'if (cleared) await _loadProfile(silent: true);',
        )),
      );

      // One dialog and one success message, so it is never shown in the
      // same frame as the dialog (which would hide it).
      expect(_count(replace + shown, 'showAnalysisUpdatePrompt('), 1);
      expect(
        _count(
          replace + shown,
          _code("'Your CV has been replaced successfully.'"),
        ),
        1,
      );
    });
  });

  group('Profile, changing the career goal', () {
    test('the Career Goal row saves through _editCareerGoal', () {
      final card = _method(_profile, 'Widget _buildCareerProfile() {');
      final row = card.indexOf("'Career Goal',");
      expect(row, isNot(-1));
      final nextRow = card.indexOf('_infoRow(', row);
      expect(nextRow, isNot(-1));

      final goalRow = card.substring(row, nextRow);
      expect(goalRow, contains('onEdit: _editCareerGoal'));
      expect(goalRow, isNot(contains('_editDropdownField(')));
    });

    test('a new goal goes through changeCareerGoal; the same goal saves '
        'nothing', () {
      final edit =
          _code(_method(_profile, 'Future<void> _editCareerGoal() async {'));

      expect(
        edit,
        contains(_code(
          "if (!SavedResults.sameCareerGoal(_user['careerGoalId'], "
          'selected)) { '
          'cleared = await _userService.changeCareerGoal(selected, '
          'whenLate: (removed) { if (mounted) showSaved(selected, removed); '
          '}, ); '
          'savedId = selected; '
          '}',
        )),
      );
      expect(_count(edit, '_userService.changeCareerGoal('), 1);

      // The goal is never saved with updateUser, which removes nothing.
      expect(edit, isNot(contains('updateUser(')));
      expect(edit, isNot(contains('buildUpdate')));
    });

    test('the result is taken from the running save, also when the sheet '
        'is swiped away while it saves', () {
      final edit =
          _code(_method(_profile, 'Future<void> _editCareerGoal() async {'));

      final sheet = edit.indexOf(_code('await _editDropdownField('));
      expect(sheet, isNot(-1));
      expect(
        edit,
        contains(_code('save: (selected) => saving = saveGoal(selected)')),
      );

      final wait = edit.indexOf(_code(
        'final running = saving; if (running == null) return; '
        'final result = await running; if (!mounted) return; '
        'final id = savedId; '
        'if (id != null) { await showSaved(id, cleared); return; } '
        '_showFieldMessage(result.message, isError: result.isError, '
        'duration: result.duration); '
        'if (failed) _loadProfile(silent: true);',
      ));
      expect(wait, greaterThan(sheet));
    });

    test('the dialog opens at once, the success message comes after it, then '
        'the page reloads in place', () {
      final edit =
          _code(_method(_profile, 'Future<void> _editCareerGoal() async {'));

      expect(
        edit,
        contains(_code(
          'Future<void> showSaved(String id, bool removed) async { '
          "setState(() => _user = {..._user, 'careerGoalId': id}); "
          'var wentToAnalysis = false; '
          'if (removed) { '
          'wentToAnalysis = await showAnalysisUpdatePrompt(context, '
          'reason: AnalysisUpdateReason.newCareerGoal); '
          'if (!mounted) return; '
          '} '
          'if (!wentToAnalysis) _showFieldMessage(savedMessage); '
          '_loadProfile(silent: true); '
          '}',
        )),
      );

      // No wait for a reload before the dialog: it changed nothing on
      // screen and left the page tappable.
      expect(edit, isNot(contains('await _loadProfile')));
      expect(_count(edit, 'showAnalysisUpdatePrompt('), 1);
    });

    test('the messages are the ones the user already knows', () {
      final edit =
          _code(_method(_profile, 'Future<void> _editCareerGoal() async {'));

      // The success message is built like every other field's.
      expect(edit, contains(_code("const label = 'Career Goal';")));
      expect(
        edit,
        contains(_code(r"const savedMessage = '$label updated successfully.';")),
      );
      expect(
        edit,
        contains(_code(
          'return (message: savedMessage, isError: false, duration: null);',
        )),
      );

      // Offline (also the transaction's own time limit) is an error.
      expect(
        edit,
        contains(_code(
          'final offline = e is TimeoutException || '
          '(e is FirebaseException && '
          "(e.code == 'unavailable' || e.code == 'deadline-exceeded'));",
        )),
      );
      expect(
        edit,
        contains(_code(
          "message: offline ? 'No internet connection. Please try again.' "
          ": 'Could not save your changes. Please try again.', "
          'isError: true,',
        )),
      );
      expect(edit, isNot(contains("You're offline")));
    });

    test('the dropdown sheet keeps saving the other fields with updateUser',
        () {
      final dropdown =
          _code(_method(_profile, 'Future<void> _editDropdownField({'));

      expect(
        dropdown,
        contains(_code(
          'buildUpdate: save == null ? () => {fieldKey: selected} : null, '
          'customSave: save == null ? null : (_) => save(selected!), '
          'showResult: save == null, );',
        )),
      );
    });
  });

  group('Profile, the edit sheet', () {
    test('every save result closes the sheet through closeEditSheet', () {
      final sheet = _code(_method(_profile, 'Future<void> _showEditSheet({'));

      expect(_count(sheet, _code('closeEditSheet(sheetContext,')), 4);

      // Only Cancel pops the sheet itself: nothing is saving then, so
      // nothing can be open above it.
      expect(_count(sheet, 'Navigator.pop('), 1);
      expect(
        sheet,
        contains(_code(
          'onPressed: isSaving ? null : () => Navigator.pop(sheetContext),',
        )),
      );
    });

    test('Career Goal shows its own message; the other fields as before',
        () {
      final sheet = _code(_method(_profile, 'Future<void> _showEditSheet({'));

      expect(sheet, contains(_code('bool showResult = true, }) async {')));
      final closed = sheet.indexOf(
        _code('if (!mounted || result == null) return;'),
      );
      final skip = sheet.indexOf(_code('if (!showResult) return;'));
      final message = sheet.indexOf(_code('_showFieldMessage('));
      expect(closed, isNot(-1));
      expect(skip, greaterThan(closed));
      expect(message, greaterThan(skip));
    });
  });

  group('Profile, loading', () {
    test('an analysis of an older CV is not shown', () {
      final load = _code(_method(_profile, 'Future<void> _loadProfile({'));

      expect(
        load,
        contains(_code(
          '_analysis = '
          'SavedResults.belongsToCurrentCv(analysis, user) ? analysis : null;',
        )),
      );
    });
  });

  group('UserService', () {
    test('replaceCv and changeCareerGoal are one transaction each, with the '
        'time limit that keeps a late result', () {
      for (final signature in [
        'Future<bool> replaceCv({',
        'Future<bool> changeCareerGoal(',
      ]) {
        final raw = _method(_userService, signature);
        final method = _code(raw);

        expect(_count(raw, '_db.runTransaction<bool>('), 1, reason: signature);
        expect(raw, isNot(contains('batch')), reason: signature);

        // Both results are read inside the transaction.
        expect(raw, contains('tx.get(_latestAnalysisDoc)'), reason: signature);
        expect(raw, contains('tx.get(_latestCvReviewDoc)'), reason: signature);

        // The only time limit is the one that hands a late result back.
        expect(raw, isNot(contains('.timeout(')), reason: signature);
        expect(
          method,
          endsWith(_code(
            'return waitForTransaction(transaction, '
            'limit: _transactionTimeLimit, whenLate: whenLate);',
          )),
          reason: signature,
        );
      }
    });

    test('a goal change writes exactly what goalChangeWrites decided', () {
      final change =
          _code(_method(_userService, 'Future<bool> changeCareerGoal('));

      expect(
        change,
        contains(_code(
          'final writes = SavedResults.goalChangeWrites('
          'careerGoalId: careerGoalId, user: user.data(), '
          'analysis: analysis.data(), hasReview: review.exists); '
          'if (writes == null) return false; '
          "tx.update(_userDoc, {'careerGoalId': careerGoalId, "
          "'updatedAt': FieldValue.serverTimestamp()}); "
          '_applyResultWrites(tx, writes); '
          'return writes.clearsResults;',
        )),
      );
    });

    test('a CV replace writes exactly what cvReplaceWrites decided', () {
      final replace = _code(_method(_userService, 'Future<bool> replaceCv({'));

      expect(
        replace,
        contains(_code(
          'final writes = SavedResults.cvReplaceWrites('
          'hasAnalysis: analysis.exists, hasReview: review.exists);',
        )),
      );
      expect(
        replace,
        contains(_code(
          '_applyResultWrites(tx, writes); return writes.clearsResults;',
        )),
      );
    });

    test('each decision is one write, made in one place only', () {
      final source = _read(_userService);
      final apply =
          _code(_method(_userService, 'void _applyResultWrites('));

      expect(
        apply,
        contains(_code(
          'final kept = writes.keptAnalysis; '
          'if (kept != null) { tx.set(_latestAnalysisDoc, '
          "{...kept, 'updatedAt': FieldValue.serverTimestamp()}); }",
        )),
      );
      expect(
        apply,
        contains(_code('if (writes.removeAnalysis) '
            'tx.delete(_latestAnalysisDoc);')),
      );
      expect(
        apply,
        contains(_code('if (writes.removeReview) '
            'tx.delete(_latestCvReviewDoc);')),
      );

      // The kept analysis replaces the document: a merge would leave the
      // old result.
      expect(apply, isNot(contains('SetOptions')));

      // Nothing else removes or rewrites a result.
      expect(_count(source, 'tx.delete('), 2);
      expect(_count(apply, 'tx.delete('), 2);
      expect(_count(source, 'tx.set(_latestAnalysisDoc'), 1);
      expect(_count(source, '_applyResultWrites(tx, writes)'), 2);

      // Outside a transaction only the profile photo is deleted.
      expect(_count(source, '.delete()'), 1);
      expect(source, contains('_photoDoc.delete()'));
    });

    test('the user document is updated, never set', () {
      final source = _read(_userService);

      expect(source, isNot(contains('tx.set(_userDoc')));
      expect(source, isNot(contains('SetOptions')));

      // Its only set is the creation of the account.
      expect(_count(source, '_userDoc.set('), 1);
      expect(
        _method(_userService, 'Future<void> createUser({'),
        contains('_userDoc.set('),
      );

      for (final signature in [
        'Future<bool> replaceCv({',
        'Future<bool> changeCareerGoal(',
      ]) {
        final method = _method(_userService, signature);

        expect(_count(method, 'tx.update(_userDoc'), 1, reason: signature);
        expect(method, isNot(contains('_userDoc.set(')), reason: signature);
        expect(method, isNot(contains('_userDoc.update(')),
            reason: signature);
        expect(method, isNot(contains('SetOptions')), reason: signature);
        expect(method, isNot(contains('createdAt')), reason: signature);
      }
    });

    test('a goal change writes only careerGoalId and updatedAt to the user '
        'document', () {
      final keys = _userDocUpdateKeys(
        _method(_userService, 'Future<bool> changeCareerGoal('),
      );

      expect(keys, {'careerGoalId', 'updatedAt'});
      expect(_userFields, containsAll(keys));
    });

    test('a CV replace writes only cv and updatedAt to the user document',
        () {
      final replace = _method(_userService, 'Future<bool> replaceCv({');
      final keys = _userDocUpdateKeys(replace);

      expect(keys, {'cv', 'updatedAt'});
      expect(_userFields, containsAll(keys));

      // The CV text goes to the same document as before.
      expect(replace, contains('tx.set(_cvDoc, {'));
    });

    test('an analysis is saved only as analysisToSave gives it, and refused '
        'when it gives nothing', () {
      final save =
          _code(_method(_userService, 'Future<void> saveLatestAnalysis('));

      expect(
        save,
        contains(_code(
          'final userSnapshot = await _userDoc.get(); '
          'final toSave = SavedResults.analysisToSave(analysis, '
          'user: userSnapshot.data(), '
          'analyzedCvUploadedAt: analyzedCvUploadedAt); '
          'if (toSave == null) throw const OutdatedResultsException(); '
          'await _latestAnalysisDoc.set({...toSave,',
        )),
      );
      expect(_count(save, '_latestAnalysisDoc.set('), 1);
      expect(save, isNot(contains('...analysis')));
      expect(save, isNot(contains("'cvUploadedAt'")));
    });

    test('one rule says which analysis is valid', () {
      final valid = _method(
        _userService,
        'Future<bool> hasValidLatestAnalysis() async {',
      );

      expect(valid, contains('SavedResults.isValidAnalysis('));
    });
  });

  // A transaction cannot be cancelled. After the time limit the user is
  // told the save failed, but it may still be saved: Profile then gets the
  // result through whenLate and shows it.
  group('UserService.waitForTransaction', () {
    const limit = Duration(milliseconds: 20);

    test('a save in time gives its result; whenLate is not called', () async {
      final late = <bool>[];

      expect(
        await UserService.waitForTransaction(
          Future.value(true),
          limit: limit,
          whenLate: late.add,
        ),
        isTrue,
      );
      await Future<void>.delayed(limit * 2);
      expect(late, isEmpty);
    });

    test('a save after the limit: the caller gets a time-out, then whenLate '
        'gets the result', () async {
      final transaction = Completer<bool>();
      final late = <bool>[];

      await expectLater(
        UserService.waitForTransaction(
          transaction.future,
          limit: limit,
          whenLate: late.add,
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(late, isEmpty);

      transaction.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(late, [true]);
    });

    test('a save that fails after the limit changed nothing: whenLate is '
        'not called and nothing is thrown', () async {
      final transaction = Completer<bool>();
      final late = <bool>[];

      await expectLater(
        UserService.waitForTransaction(
          transaction.future,
          limit: limit,
          whenLate: late.add,
        ),
        throwsA(isA<TimeoutException>()),
      );

      transaction.completeError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(late, isEmpty);
    });

    test('a save that fails in time gives its own error', () async {
      final late = <bool>[];

      await expectLater(
        UserService.waitForTransaction<bool>(
          Future.error(
            FirebaseException(plugin: 'cloud_firestore', code: 'aborted'),
          ),
          limit: limit,
          whenLate: late.add,
        ),
        throwsA(
          isA<FirebaseException>().having((e) => e.code, 'code', 'aborted'),
        ),
      );
      await Future<void>.delayed(limit * 2);
      expect(late, isEmpty);
    });
  });

  group('AI Career Analysis', () {
    test('saves the analysis with the upload time of the CV it read', () {
      final source = _code(_read(_careerAnalysis));
      final load = _code(_method(
        _careerAnalysis,
        'Future<void> _loadCareerAnalysisPage() async {',
      ));
      final save = _code(_method(_careerAnalysis, 'Future<void> _saveAnalysis('));

      expect(source, contains(_code('Object? _cvUploadedAt;')));
      expect(
        load,
        contains(_code(
          "_cvUploadedAt = cvData is Map ? cvData['uploadedAt'] : null;",
        )),
      );
      expect(
        save,
        contains(_code(
          'save: (a) => _userService.saveLatestAnalysis(a, '
          'analyzedCvUploadedAt: _cvUploadedAt),',
        )),
      );
    });

    test('a refused save is not tried again and is not a cancel', () async {
      final save = _code(_method(_careerAnalysis, 'Future<void> _saveAnalysis('));
      bool isRefusal(Object error) =>
          error is FirebaseException && error.code == 'permission-denied';

      // The screen's own rule for a refusal by the database rules.
      expect(
        save,
        contains(_code(
          'isRefusal: (error) => '
          "error is FirebaseException && error.code == 'permission-denied'",
        )),
      );

      // With that rule an outdated save is given back as it is, with no
      // second save without the optional fields.
      var saves = 0;
      await expectLater(
        CareerAnalysisPipeline.saveWithFallback(
          {
            'careerGoalId': 'product_manager',
            'analysisVersion': CareerAnalysisPipeline.analysisVersion,
          },
          save: (_) async {
            saves++;
            throw const OutdatedResultsException();
          },
          isRefusal: isRefusal,
        ),
        throwsA(isA<OutdatedResultsException>()),
      );
      expect(saves, 1);

      // A cancel is silent; a refused save must reach the error message.
      expect(const OutdatedResultsException(), isNot(isA<AnalysisCancelled>()));
    });

    test('a refused save shows the usual message, never the error text', () {
      final analyze =
          _code(_method(_careerAnalysis, 'Future<void> _analyzeCv() async {'));

      final save = analyze.indexOf(_code('await _saveAnalysis(finalAnalysis);'));
      final handler = analyze.indexOf(_code(
        "} catch (e) { debugPrint('CAREER ANALYSIS ERROR: \$e'); "
        'if (!mounted) return; '
        'setState(() { _isAnalyzing = false; '
        "_errorMessage = 'Could not analyze your CV. Please try again.'; "
        '}); }',
      ));
      expect(save, isNot(-1));
      expect(handler, greaterThan(save));

      // Between the save and that handler only the silent cancel is caught.
      final between = analyze.substring(save, handler);
      expect(_count(between, 'catch'), 0);
      expect(_count(between, '}on '), 1);
      expect(between, contains(_code('} on AnalysisCancelled {')));

      expect(_read(_careerAnalysis), isNot(contains(r'_errorMessage = e')));
      expect(_read(_careerAnalysis), isNot(contains(r"_errorMessage = '$e")));
    });
  });

  group('the dialog', () {
    test('has one title and one message for each reason', () {
      final source = _joinLiterals(
        _read('lib/widgets/analysis_update_prompt.dart'),
      );

      expect(_count(source, "'Results Removed'"), 1);
      expect(source, isNot(contains('Update Your Results')));
      expect(
        source,
        contains(
          "'Results and profile sections from the old CV were removed. Run "
          'AI Career Analysis. It fills them from your new CV. Then use CV '
          "Improvement Assistant.'",
        ),
      );
      expect(
        source,
        contains(
          "'Results based on the old career goal were removed. Profile "
          'sections from your CV are kept. Run AI Career Analysis. Then use '
          "CV Improvement Assistant.'",
        ),
      );
    });
  });
}
