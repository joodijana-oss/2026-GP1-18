import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants/profile_options.dart';
import 'saved_results.dart';
 
class UserService {
  // Firestore writes never fail while offline: they wait for the server.
  // Without a limit the screen would show a spinner forever, so every
  // write gives up after this long and the caller shows its error message.
  static const Duration _writeTimeout = Duration(seconds: 15);

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
 
  String get _uid {
    final user = _auth.currentUser;
 
    if (user == null) {
      throw Exception('No logged-in user');
    }
 
    return user.uid;
  }
 
  DocumentReference<Map<String, dynamic>> get _userDoc =>
      _db.collection('users').doc(_uid);
 
  DocumentReference<Map<String, dynamic>> get _cvDoc =>
      _userDoc.collection('private').doc('cv');
 
  // Profile photo, kept as a small image inside Firestore (the free plan
  // has no Cloud Storage). Owner-only, like the CV text.
  DocumentReference<Map<String, dynamic>> get _photoDoc =>
      _userDoc.collection('private').doc('photo');

  DocumentReference<Map<String, dynamic>> get _latestAnalysisDoc =>
      _userDoc.collection('analysis').doc('latest');
 
  DocumentReference<Map<String, dynamic>> get _latestCvReviewDoc =>
      _userDoc.collection('cvImprovement').doc('latest');
 
  // ---------------------------------------------------------
  // ACCOUNT
  // ---------------------------------------------------------
 
  Future<void> createUser({
    required String fullName,
    required String email,
  }) async {
    await _userDoc.set({
      'fullName': fullName,
      'email': email,
      'profileCompleted': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }).timeout(_writeTimeout);
  }
 
  // ---------------------------------------------------------
  // PROFILE SETUP
  // ---------------------------------------------------------
 
  Future<void> saveProfile({
    required String university,
    required String degree,
    required String major,
    required String graduationStatus,
    required int graduationYear,
    required String careerGoalId,
    required String experienceLevel,
  }) async {
    await _userDoc.update({
      'university': university,
      'degree': degree,
      'major': major,
      'graduationStatus': graduationStatus,
      'graduationYear': graduationYear,
      'careerGoalId': careerGoalId,
      'experienceLevel': experienceLevel,
      'profileCompleted': true,
      'updatedAt': FieldValue.serverTimestamp(),
    }).timeout(_writeTimeout);
  }
 
  // ---------------------------------------------------------
  // USER DATA
  // ---------------------------------------------------------
 
  Future<Map<String, dynamic>?> getUser() async {
    final snapshot = await _userDoc.get();
    final data = snapshot.data();
    if (data == null) return null;

    // A student whose graduation date has passed becomes a graduate
    // automatically (see ProfileOptions.effectiveGraduationStatus).
    final status = ProfileOptions.effectiveGraduationStatus(
      data['graduationStatus']?.toString(),
      year: data['graduationYear'],
      month: data['graduationMonth'],
    );

    if (status != null && status != data['graduationStatus']) {
      data['graduationStatus'] = status;
      try {
        await _userDoc.update({
          'graduationStatus': status,
          'updatedAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 4));
      } catch (_) {
        // Offline or not allowed: still show the right status this session.
      }
    }

    return data;
  }
 
  Future<void> updateUser(
    Map<String, dynamic> data,
  ) async {
    await _userDoc.update({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
    }).timeout(_writeTimeout);
  }
 
  // ---------------------------------------------------------
  // PROFILE PHOTO (optional)
  // ---------------------------------------------------------

  // Firestore documents are limited to 1 MB; the app shrinks photos to
  // far below this before saving.
  static const int maxPhotoBytes = 400 * 1024;

  Future<Uint8List?> getProfilePhoto() async {
    final snapshot = await _photoDoc.get();
    final value = snapshot.data()?['bytes'];
    return value is Blob ? value.bytes : null;
  }

  Future<void> saveProfilePhoto(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxPhotoBytes) {
      throw ArgumentError('Photo is empty or too large.');
    }
    await _photoDoc.set({
      'bytes': Blob(bytes),
      'updatedAt': FieldValue.serverTimestamp(),
    }).timeout(_writeTimeout);
  }

  Future<void> deleteProfilePhoto() async {
    await _photoDoc.delete().timeout(_writeTimeout);
  }

  // ---------------------------------------------------------
  // CV
  // ---------------------------------------------------------
 
  // First CV, saved in Profile Setup: there are no results to remove yet.
  // Replacing the CV in the profile goes through replaceCv.
  Future<void> saveCv({
    required String fileName,
    required String text,
  }) async {
    final batch = _db.batch();
 
    batch.update(
      _userDoc,
      {
        'cv': {
          'fileName': fileName,
          'uploadedAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
 
    batch.set(
      _cvDoc,
      {
        'text': text,
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
 
    await batch.commit().timeout(_writeTimeout);
  }
 
  /// Saves a new CV and, in the same transaction, removes the results made
  /// from the old one (the analysis with the profile data read from the CV,
  /// and the CV review). Returns true when something was removed.
  ///
  /// A transaction needs the server: offline it fails and nothing changes.
  /// [whenLate] runs if it is saved after the time limit, when the caller
  /// was already told it failed ([waitForTransaction]).
  Future<bool> replaceCv({
    required String fileName,
    required String text,
    void Function(bool cleared)? whenLate,
  }) {
    final transaction = _db.runTransaction<bool>(
      (tx) async {
        final analysis = await tx.get(_latestAnalysisDoc);
        final review = await tx.get(_latestCvReviewDoc);

        final writes = SavedResults.cvReplaceWrites(
          hasAnalysis: analysis.exists,
          hasReview: review.exists,
        );

        // The database accepts only an update of the user document.
        tx.update(_userDoc, {
          'cv': {
            'fileName': fileName,
            'uploadedAt': FieldValue.serverTimestamp(),
          },
          'updatedAt': FieldValue.serverTimestamp(),
        });

        tx.set(_cvDoc, {
          'text': text,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        _applyResultWrites(tx, writes);

        return writes.clearsResults;
      },
      timeout: _writeTimeout,
    );

    return waitForTransaction(
      transaction,
      limit: _transactionTimeLimit,
      whenLate: whenLate,
    );
  }

  Future<String?> getCvText() async {
    final snapshot = await _cvDoc.get();
 
    return snapshot.data()?['text'] as String?;
  }
 
  // ---------------------------------------------------------
  // CAREER GOAL
  // ---------------------------------------------------------

  /// Saves a new career goal and, in the same transaction, removes the
  /// results made for the old goal: the goal-based part of the analysis and
  /// the CV review. The profile data read from the CV is kept. Returns true
  /// when something was removed, and false (nothing written) when the goal
  /// is the one already saved.
  ///
  /// A transaction needs the server: offline it fails and nothing changes.
  /// [whenLate] runs if it is saved after the time limit, when the caller
  /// was already told it failed ([waitForTransaction]).
  Future<bool> changeCareerGoal(
    String careerGoalId, {
    void Function(bool cleared)? whenLate,
  }) {
    final transaction = _db.runTransaction<bool>(
      (tx) async {
        final user = await tx.get(_userDoc);
        final analysis = await tx.get(_latestAnalysisDoc);
        final review = await tx.get(_latestCvReviewDoc);

        final writes = SavedResults.goalChangeWrites(
          careerGoalId: careerGoalId,
          user: user.data(),
          analysis: analysis.data(),
          hasReview: review.exists,
        );

        // The goal already saved: nothing to write
        if (writes == null) return false;

        // The database accepts only an update of the user document.
        tx.update(_userDoc, {
          'careerGoalId': careerGoalId,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        _applyResultWrites(tx, writes);

        return writes.clearsResults;
      },
      timeout: _writeTimeout,
    );

    return waitForTransaction(
      transaction,
      limit: _transactionTimeLimit,
      whenLate: whenLate,
    );
  }

  // ---------------------------------------------------------
  // REMOVING OUTDATED RESULTS
  // ---------------------------------------------------------

  // How long replaceCv and changeCareerGoal wait for the server.
  static const Duration _transactionTimeLimit = Duration(seconds: 20);

  /// Waits up to [limit] for [transaction], then throws
  /// [TimeoutException]. A transaction cannot be cancelled, so it may still
  /// be saved after that: then [whenLate] gets its result. One that fails
  /// late changed nothing, so nothing is reported.
  static Future<T> waitForTransaction<T>(
    Future<T> transaction, {
    required Duration limit,
    void Function(T result)? whenLate,
  }) async {
    try {
      return await transaction.timeout(limit);
    } on TimeoutException {
      if (whenLate != null) {
        unawaited(transaction.then(whenLate, onError: (_) {}));
      }
      rethrow;
    }
  }

  // The ONLY code that removes saved results or cuts the analysis down to
  // its CV data. It makes exactly the writes SavedResults worked out,
  // inside the save's transaction.
  void _applyResultWrites(Transaction tx, ResultWrites writes) {
    final kept = writes.keptAnalysis;

    // It replaces the whole document, so every other field is gone.
    if (kept != null) {
      tx.set(_latestAnalysisDoc, {
        ...kept,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    if (writes.removeAnalysis) tx.delete(_latestAnalysisDoc);
    if (writes.removeReview) tx.delete(_latestCvReviewDoc);
  }

  // ---------------------------------------------------------
  // CAREER ANALYSIS
  // ---------------------------------------------------------
 
  Future<Map<String, dynamic>?> getLatestAnalysis() async {
    final snapshot = await _latestAnalysisDoc.get();
 
    return snapshot.data();
  }
 
  /// [analyzedCvUploadedAt] is the upload time of the CV that was analysed.
  /// The analysis keeps running after the user leaves its screen, so the CV
  /// or the career goal may have changed since: then nothing is saved and
  /// [OutdatedResultsException] is thrown.
  Future<void> saveLatestAnalysis(
    Map<String, dynamic> analysis, {
    Object? analyzedCvUploadedAt,
  }) async {
    final userSnapshot = await _userDoc.get();
 
    // With the time of the CV it was made from; null = outdated
    final toSave = SavedResults.analysisToSave(
      analysis,
      user: userSnapshot.data(),
      analyzedCvUploadedAt: analyzedCvUploadedAt,
    );

    if (toSave == null) throw const OutdatedResultsException();
 
    await _latestAnalysisDoc.set({
      ...toSave,
 
      // وقت تنفيذ التحليل
      'analyzedAt':
          FieldValue.serverTimestamp(),
 
      'updatedAt':
          FieldValue.serverTimestamp(),
    }).timeout(_writeTimeout);
  }
 
  // ---------------------------------------------------------
  // CHECK IF SAVED ANALYSIS BELONGS TO CURRENT CV
  // ---------------------------------------------------------
 
  Future<bool> hasValidLatestAnalysis() async {
    final userSnapshot =
        await _userDoc.get();
 
    final analysisSnapshot =
        await _latestAnalysisDoc.get();
 
    return SavedResults.isValidAnalysis(
      analysisSnapshot.data(),
      userSnapshot.data(),
    );
  }

  /// True when both career goal ids are filled and equal.
  bool _sameCareerGoal(dynamic current, dynamic saved) =>
      SavedResults.sameCareerGoal(current, saved);
 
  // ---------------------------------------------------------
  // GET ANALYSIS ONLY IF IT BELONGS TO CURRENT CV
  // ---------------------------------------------------------
 
  Future<Map<String, dynamic>?>
      getValidLatestAnalysis() async {
    final isValid =
        await hasValidLatestAnalysis();
 
    if (!isValid) {
      return null;
    }
 
    return getLatestAnalysis();
  }
 
  // ---------------------------------------------------------
  // PROFILE DATA FROM LATEST ANALYSIS
  // ---------------------------------------------------------
 
  Future<Map<String, dynamic>?>
      getProfileAnalysisData() async {
    final analysis =
        await getLatestAnalysis();
 
    if (analysis == null) {
      return null;
    }
 
    return {
      'currentSkills':
          analysis['currentSkills'] ?? [],
      'education':
          analysis['education'] ?? [],
      'certifications':
          analysis['certifications'] ?? [],
      'projects':
          analysis['projects'] ?? [],
      'experience':
          analysis['experience'] ?? [],
      'strengths':
          analysis['strengths'] ?? [],
      'skillGaps':
          analysis['skillGaps'] ?? [],
      'careerGoalId':
          analysis['careerGoalId'],
      'careerGoalName':
          analysis['careerGoalName'],
    };
  }
 
  // ---------------------------------------------------------
  // CV IMPROVEMENT (latest review, same idea as the analysis)
  // ---------------------------------------------------------
 
  // Saves the latest CV review and links it to the current CV
  Future<void> saveLatestCvReview(
    Map<String, List<Map<String, dynamic>>> areas,
  ) async {
    final userSnapshot = await _userDoc.get();
    final userData = userSnapshot.data();
 
    final cvData = userData?['cv'];
 
    Timestamp? cvUploadedAt;
 
    if (cvData is Map && cvData['uploadedAt'] is Timestamp) {
      cvUploadedAt = cvData['uploadedAt'] as Timestamp;
    }
 
    await _latestCvReviewDoc.set({
      'areas': areas,
      // The review uses the career goal name, so it belongs to this goal.
      'careerGoalId': userData?['careerGoalId'],
      'cvUploadedAt': cvUploadedAt,
      'reviewedAt': FieldValue.serverTimestamp(),
    }).timeout(_writeTimeout);
  }
 
  // Returns the review only if it belongs to the current CV and goal.
  // A CV replace or goal change removes it; this check covers reviews
  // saved before that.
  Future<Map<String, List<Map<String, dynamic>>>?>
      getValidLatestCvReview() async {
    final userSnapshot = await _userDoc.get();
    final reviewSnapshot = await _latestCvReviewDoc.get();
 
    final userData = userSnapshot.data();
    final reviewData = reviewSnapshot.data();
 
    if (userData == null || reviewData == null) {
      return null;
    }
 
    final cvData = userData['cv'];
 
    if (cvData is! Map) {
      return null;
    }
 
    final currentCvUploadedAt = cvData['uploadedAt'];
    final reviewedCvUploadedAt = reviewData['cvUploadedAt'];
 
    if (currentCvUploadedAt is! Timestamp ||
        reviewedCvUploadedAt is! Timestamp ||
        currentCvUploadedAt != reviewedCvUploadedAt) {
      return null;
    }

    // A review saved for another career goal (or saved before the goal was
    // stored with it) is not shown; the user reviews the CV again.
    if (!_sameCareerGoal(
      userData['careerGoalId'],
      reviewData['careerGoalId'],
    )) {
      return null;
    }
 
    final rawAreas = reviewData['areas'];
 
    if (rawAreas is! Map) {
      return null;
    }
 
    final areas = <String, List<Map<String, dynamic>>>{};
 
    rawAreas.forEach((key, value) {
      final items = <Map<String, dynamic>>[];
 
      if (value is List) {
        for (final item in value) {
          if (item is Map) {
            items.add(Map<String, dynamic>.from(item));
          }
        }
      }
 
      areas[key.toString()] = items;
    });
 
    return areas;
  }
}

/// Thrown by [UserService.saveLatestAnalysis] when the CV or the career goal
/// changed while the analysis was running. Never shown to the user.
class OutdatedResultsException implements Exception {
  const OutdatedResultsException();

  @override
  String toString() =>
      'OutdatedResultsException: the CV or the career goal changed while '
      'the analysis was running.';
}
