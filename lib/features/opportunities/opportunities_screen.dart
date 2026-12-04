import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/profile_options.dart';
import '../../models/opportunity.dart';
import '../../services/content_based_recommender.dart';
import '../../services/opportunity_recommender.dart';
import '../../services/opportunity_service.dart';
import '../../services/user_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_button_metrics.dart';
import '../../theme/app_radii.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/recommender_choices.dart';
import '../career_analysis/career_analysis_screen.dart';
import '../certifications/certification_setup_memory.dart';
import 'opportunity_details_screen.dart';
import 'opportunity_labels.dart';
import 'opportunity_setup_memory.dart';

/// Opportunity Radar: training programs, bootcamps, hackathons, meetups,
/// webinars and courses that match the user's career goal and skills.
///
/// Flow (the same as the Certification Recommender's):
///  - no valid AI Career Analysis  -> ask the user to complete it first
///  - analysis found, and it is the first time, a new analysis or the
///    career goal changed          -> the setup page: the user chooses what
///                                    they want (close skill gaps /
///                                    strengthen skills)
///  - analysis found, nothing changed since the last time
///                                 -> the results open straight away with
///                                    the last choice
///  - "Change" on the results      -> back to the setup page; the back arrow
///                                    returns to the same results
///  - results                      -> the open opportunities that work on
///                                    the chosen skills, with type and
///                                    source filters
///  - nothing works on them        -> a short message, with no list
///
/// Matching runs on the phone, so changing a filter updates the list
/// instantly. The choice is remembered on this device for each signed-in
/// user when Find Opportunities is tapped, and the filters are remembered
/// on this device; nothing is saved in Firestore.
class OpportunitiesScreen extends StatefulWidget {
  const OpportunitiesScreen({
    super.key,
    this.userService,
    this.opportunityService,
    this.currentUserId,
    this.asksHowMany = OpportunitySetupMemory.asksHowMany,
  });

  /// Only tests pass these. The app uses the real services and the signed-in
  /// Firebase user.
  final UserService? userService;
  final OpportunityService? opportunityService;
  final String? Function()? currentUserId;

  /// "How many?" (Top 5 / Top 10 / All) on the setup page. The app uses
  /// [OpportunitySetupMemory.asksHowMany]; only a test passes another value.
  final bool asksHowMany;

  @override
  State<OpportunitiesScreen> createState() => _OpportunitiesScreenState();
}

enum _ScreenState { loading, noAnalysis, start, matching, error, ready }

/// Joins names for a sentence: "A", "A and B", "A, B, and C".
///
/// Kept outside the screen so a test can check it.
@visibleForTesting
String joinWithAnd(List<String> items) {
  if (items.length <= 1) return items.join();
  if (items.length == 2) return '${items[0]} and ${items[1]}';
  final allButLast = items.sublist(0, items.length - 1).join(', ');
  return '$allButLast, and ${items.last}';
}

/// [joinWithAnd] with at most the names [OpportunityLabels.shortList]
/// shows; the rest are counted: "A, B, C, and 5 more".
@visibleForTesting
String joinShortWithAnd(List<String> items) {
  final list = OpportunityLabels.shortList(items);
  if (list.more == 0) return joinWithAnd(items);
  return joinWithAnd([
    ...items.take(items.length - list.more),
    '${list.more} more',
  ]);
}

class _OpportunitiesScreenState extends State<OpportunitiesScreen>
    with SingleTickerProviderStateMixin {
  static const String _typeKey = 'opportunity_filter_type';
  static const String _sourceKey = 'opportunity_filter_source';

  /// Opportunities that only fit the career goal, and work on none of the
  /// chosen skills, are not listed (as in the Certification Recommender).
  /// Set to true to list them again at the end of the list.
  static const bool _listGoalOnly = false;

  // Created only when first used, so a test can pass its own services and
  // Firebase is never touched.
  late final UserService _userService = widget.userService ?? UserService();
  late final OpportunityService _opportunityService =
      widget.opportunityService ?? OpportunityService();
  final OpportunitySetupMemory _memory = const OpportunitySetupMemory();

  late final AnimationController _iconController;

  // The same scroll view stays on screen when switching between the results
  // and the setup page, so it is moved back to the top by hand.
  final ScrollController _scrollController = ScrollController();

  _ScreenState _state = _ScreenState.loading;
  Map<String, dynamic>? _analysis;
  OpportunityRecommendations? _recs;

  /// What the results list ([_listOf] without filters), and what the
  /// filters and "How many?" leave of it.
  List<OpportunityMatch> _listed = const [];
  List<OpportunityMatch> _shown = const [];
  int _filteredCount = 0;

  /// True when nothing is listed and the other choice would list nothing
  /// either, so the message does not tell the user to switch.
  bool _otherChoiceEmpty = false;

  /// The opportunities, read once per visit (and again on pull to refresh),
  /// so Find Opportunities after "Change" works offline.
  List<Opportunity>? _catalog;
  String _careerName = '';
  DateTime _now = DateTime.now();

  OpportunityGoal _goal = OpportunityGoal.closeGaps;
  int? _limit = CertificationSetupMemory.defaultLimit;

  // Who is signed in, and which analysis and career goal are on screen.
  // Saved with the choice so the next visit can tell if anything changed.
  String? _uid;
  String? _analysisKey;
  String? _careerGoalId;

  // True while the user is on the setup page after tapping "Change". The
  // choice the results were made with is kept, so going back restores it
  // without changing anything.
  bool _changingChoices = false;
  OpportunityGoal _goalBeforeChange = OpportunityGoal.closeGaps;
  int? _limitBeforeChange;

  /// Selected filters (null means "All").
  String? _type;
  String? _source;
  bool _filtersLoaded = false;

  /// The experience level from the profile (loaded once per visit, and
  /// again on pull to refresh). Null when unknown.
  String? _experienceLevel;
  bool _levelLoaded = false;
  static const Duration _levelTimeout = Duration(seconds: 4);

  /// Ignores the result of an older load, search or refresh when a newer
  /// one started, or when the user moved on ("Change", AI Career Analysis).
  int _loadId = 0;

  /// Ends the spinner of a pull to refresh that is still running when the
  /// setup page or the matching view opens ([_endRefreshSpinner]). The
  /// refresh's result is dropped through [_loadId].
  Completer<void>? _refreshSpinner;

  /// True after Find Opportunities failed: its choice is not saved yet. A
  /// pull to refresh that then shows the results saves it, as Try Again
  /// does.
  bool _choiceNotSaved = false;

  /// In "Strengthen my skills": for each opportunity id, the gaps that
  /// "Close my skill gaps" names for it ([_gapsNamedFor]).
  Map<String, Set<String>> _gapsNamedById = const {};

  bool get _forGaps => _goal == OpportunityGoal.closeGaps;

  /// True when back should return to the results instead of leaving.
  bool get _canReturnToResults =>
      _changingChoices && _recs != null && _state == _ScreenState.start;

  /// Pull to refresh works on these pages. Not on the setup page or while
  /// matching: there is nothing to refresh, and it must not skip the choice.
  bool get _canRefresh =>
      _state == _ScreenState.noAnalysis ||
      _state == _ScreenState.error ||
      _state == _ScreenState.ready;

  @override
  void initState() {
    super.initState();
    _iconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat();
    _load();
  }

  @override
  void dispose() {
    _iconController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// The signed-in user's id (a test can pass its own).
  String? _currentUid() {
    final fromTest = widget.currentUserId;
    return fromTest != null
        ? fromTest()
        : FirebaseAuth.instance.currentUser?.uid;
  }

  // ---------------------------------------------------------
  // CHOICES (saved only when Find Opportunities is tapped)
  // ---------------------------------------------------------
  void _chooseGoal(OpportunityGoal goal) {
    if (goal == _goal) return;
    setState(() => _goal = goal);
  }

  void _chooseLimit(int? limit) {
    if (limit == _limit) return;
    setState(() => _limit = limit);
  }

  /// "Change" on the results: open the setup page with the current choice.
  void _openChangeChoices() {
    // A pull to refresh that is still running must not take the user off
    // the setup page when it finishes, and its spinner goes away.
    _loadId++;
    _endRefreshSpinner();
    setState(() {
      _goalBeforeChange = _goal;
      _limitBeforeChange = _limit;
      _changingChoices = true;
      _state = _ScreenState.start;
    });
    _scrollToTop();
  }

  /// Back from the setup page after "Change": the same results as before,
  /// with any choice picked on the setup page dropped.
  void _backToResults() {
    setState(() {
      _goal = _goalBeforeChange;
      _limit = _limitBeforeChange;
      _changingChoices = false;
      _state = _ScreenState.ready;
    });
    _scrollToTop();
  }

  void _handleBack() {
    if (_canReturnToResults) {
      _backToResults();
    } else {
      Navigator.pop(context);
    }
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  void _endRefreshSpinner() {
    final spinner = _refreshSpinner;
    _refreshSpinner = null;
    if (spinner != null && !spinner.isCompleted) spinner.complete();
  }

  // ---------------------------------------------------------
  // FILTERS (remembered on this device)
  // ---------------------------------------------------------
  Future<void> _loadSavedFilters() async {
    if (_filtersLoaded) return;
    _filtersLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _type = _clean(prefs.getString(_typeKey));
      _source = _clean(prefs.getString(_sourceKey));
    } catch (_) {
      // Keep "All"
    }
  }

  String? _clean(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Future<void> _saveFilters() async {
    final type = _type;
    final source = _source;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (type == null) {
        await prefs.remove(_typeKey);
      } else {
        await prefs.setString(_typeKey, type);
      }
      if (source == null) {
        await prefs.remove(_sourceKey);
      } else {
        await prefs.setString(_sourceKey, source);
      }
    } catch (_) {
      // Only a convenience: the filter still works for this visit
    }
  }

  /// The opportunities the results list, best first. Everything on the
  /// results reads the list from here (the cards, the chips, "Showing X of
  /// Y", the summary count and the empty checks), so [_listGoalOnly] changes
  /// all of them at once.
  List<OpportunityMatch> _listOf(
    OpportunityRecommendations recs, {
    String? type,
    String? source,
  }) {
    return _listGoalOnly
        ? recs.filter(type: type, source: source)
        : recs.filterListed(type: type, source: source);
  }

  /// The types in the list, in the recommender's order.
  List<String> _typesOf(OpportunityRecommendations recs) => [
        for (final type in recs.types)
          if (_listed.any((m) => m.opportunity.type == type)) type,
      ];

  /// The platforms in the list, in the recommender's order.
  List<String> _sourcesOf(OpportunityRecommendations recs) => [
        for (final source in recs.sources)
          if (_listed.any((m) => m.opportunity.sourceLabel == source)) source,
      ];

  void _applyFilters() {
    final recs = _recs;
    final all = recs == null
        ? const <OpportunityMatch>[]
        : _listOf(recs, type: _type, source: _source);
    final limit = _limit;
    _filteredCount = all.length;
    // "How many?" (when it is on) counts after the Type and Source filters.
    _shown = widget.asksHowMany && limit != null
        ? all.take(limit).toList()
        : all;
  }

  void _chooseType(String? type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _applyFilters();
    });
    _saveFilters();
  }

  void _chooseSource(String? source) {
    if (source == _source) return;
    setState(() {
      _source = source;
      _applyFilters();
    });
    _saveFilters();
  }

  void _clearFilters() {
    setState(() {
      _type = null;
      _source = null;
      _applyFilters();
    });
    _saveFilters();
  }

  // ---------------------------------------------------------
  // LOAD
  // ---------------------------------------------------------
  /// Step 1: is there an AI Career Analysis for the current CV? Then show
  /// the setup page, or the results straight away if nothing changed.
  Future<void> _load() async {
    final loadId = ++_loadId;
    if (mounted) {
      setState(() {
        _state = _ScreenState.loading;
        _changingChoices = false;
      });
    }
    try {
      await _loadSavedFilters();
      _uid = _currentUid();
      final saved = _uid == null ? null : await _memory.load(_uid!);

      // Only an analysis that belongs to the current CV (and career goal)
      // counts. The part kept after a goal change has no career goal, and
      // must never reach the ranking.
      final analysis = await _userService.getValidLatestAnalysis();
      if (!mounted || loadId != _loadId) return;
      if (analysis == null ||
          CertificationSetupMemory.careerGoalIdOf(analysis) == null) {
        setState(_showNoAnalysis);
        return;
      }
      await _openWith(analysis, saved);
    } catch (e) {
      debugPrint('OpportunitiesScreen: $e');
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _analysis = null;
        _state = _ScreenState.error;
      });
    }
  }

  void _showNoAnalysis() {
    _analysis = null;
    _recs = null;
    _listed = const [];
    _shown = const [];
    _state = _ScreenState.noAnalysis;
  }

  /// The setup page for this analysis, or the results with the saved
  /// choice when nothing changed since the last search.
  Future<void> _openWith(
    Map<String, dynamic> analysis,
    SavedOpportunityRun? saved,
  ) async {
    _analysis = analysis;
    _careerName = _careerNameOf(analysis);
    _analysisKey = CertificationSetupMemory.analysisKeyOf(analysis);
    _careerGoalId = CertificationSetupMemory.careerGoalIdOf(analysis);
    _recs = null;
    _changingChoices = false;
    _choiceNotSaved = false;
    // The last choice, or the default the first time.
    _goal = saved?.goal ?? OpportunityGoal.closeGaps;
    _limit =
        saved == null ? CertificationSetupMemory.defaultLimit : saved.limit;

    final showSetup = OpportunitySetupMemory.shouldShowSetup(
      saved: saved,
      analysisKey: _analysisKey,
      careerGoalId: _careerGoalId,
    );
    if (showSetup) {
      setState(() => _state = _ScreenState.start);
      _scrollToTop();
      return;
    }

    // Nothing changed: go straight to the results. The matching view is
    // set in the same frame, so the setup page never shows.
    await _findOpportunities(remember: false);
  }

  /// The ranking for [goal]. "Strengthen my skills" is the same ranking
  /// with the current skills in place of the skill gaps
  /// ([OpportunityRecommender.strengthenInput]).
  OpportunityRecommender _recommenderFor(OpportunityGoal goal) =>
      goal == OpportunityGoal.closeGaps
          ? const OpportunityRecommender()
          : const OpportunityRecommender(
              weights: OpportunityRecommender.strengthenWeights,
            );

  Map<String, dynamic> _inputFor(
    OpportunityGoal goal,
    Map<String, dynamic> analysis,
  ) =>
      goal == OpportunityGoal.closeGaps
          ? analysis
          : OpportunityRecommender.strengthenInput(analysis);

  /// For a new list (first open, or after a refresh) the search index is
  /// built and the list ranked on a background isolate, so the spinner (or
  /// the pull to refresh animation) keeps moving. Later calls on the same
  /// list reuse that index and rank right away.
  Future<OpportunityRecommendations> _rank(
    List<Opportunity> catalog, {
    required DateTime now,
    required String? level,
  }) {
    return _recommenderFor(_goal).recommendInBackground(
      analysis: _inputFor(_goal, _analysis!),
      opportunities: catalog,
      now: now,
      experienceLevel: level,
    );
  }

  /// True when the other choice would list nothing either, with the same
  /// list, date and level. Only asked when nothing is listed; the index is
  /// already built, so it is quick.
  bool _otherIsEmpty(
    List<Opportunity> catalog, {
    required DateTime now,
    required String? level,
  }) {
    final other = _forGaps
        ? OpportunityGoal.strengthenSkills
        : OpportunityGoal.closeGaps;
    final recs = _recommenderFor(other).recommend(
      analysis: _inputFor(other, _analysis!),
      opportunities: catalog,
      now: now,
      experienceLevel: level,
    );
    return _listOf(recs).isEmpty;
  }

  /// For each opportunity id, the gaps "Close my skill gaps" names for it,
  /// with the same list, date and level. A "Strengthen my skills" result
  /// finds the gaps without the rule that names only the gaps a course
  /// names itself, so its gap line keeps only these.
  Map<String, Set<String>> _gapsNamedFor(
    List<Opportunity> catalog, {
    required DateTime now,
    required String? level,
  }) {
    const goal = OpportunityGoal.closeGaps;
    final recs = _recommenderFor(goal).recommend(
      analysis: _inputFor(goal, _analysis!),
      opportunities: catalog,
      now: now,
      experienceLevel: level,
    );
    return {
      for (final match in recs.matched)
        match.opportunity.id: match.gapSkills.toSet(),
    };
  }

  /// Puts a new ranking on screen (call inside setState).
  void _showRanking(
    OpportunityRecommendations recs, {
    required DateTime now,
    required bool otherEmpty,
    Map<String, Set<String>> gapsNamed = const {},
  }) {
    _recs = recs;
    _now = now;
    _listed = _listOf(recs);
    _otherChoiceEmpty = otherEmpty;
    _gapsNamedById = gapsNamed;
    // A selected filter that the new list does not have is ignored for
    // this visit; storage changes only when a chip is tapped.
    if (_type != null && !_typesOf(recs).contains(_type)) _type = null;
    if (_source != null && !_sourcesOf(recs).contains(_source)) {
      _source = null;
    }
    _applyFilters();
  }

  /// Step 2: the user taps "Find Opportunities" (or the results open
  /// straight away). [remember] saves the choice for the next visit.
  Future<void> _findOpportunities({bool remember = true}) async {
    if (_analysis == null) return;
    final loadId = ++_loadId;
    _choiceNotSaved = false;
    // The matching view has its own spinner.
    _endRefreshSpinner();

    setState(() => _state = _ScreenState.matching);
    try {
      final startedAt = DateTime.now();
      // The level is read at the same time as the opportunities, not after
      // them. It never throws (see _loadExperienceLevel), so leaving it
      // unawaited when getAll fails cannot cause an unhandled error.
      final levelFuture = _loadExperienceLevel(refresh: false);
      final catalog = _catalog ?? await _opportunityService.getAll();
      final level = await levelFuture;
      if (!mounted || loadId != _loadId) return;
      _catalog = catalog;

      final now = DateTime.now();
      final recs = await _rank(catalog, now: now, level: level);
      final otherEmpty = _listOf(recs).isEmpty &&
          _otherIsEmpty(catalog, now: now, level: level);
      final gapsNamed = _forGaps
          ? const <String, Set<String>>{}
          : _gapsNamedFor(catalog, now: now, level: level);

      // Keep the "matching" screen visible for a moment so it does not flash.
      const minimum = Duration(milliseconds: 900);
      final elapsed = DateTime.now().difference(startedAt);
      if (elapsed < minimum) await Future.delayed(minimum - elapsed);

      if (!mounted || loadId != _loadId) return;
      setState(() {
        _showRanking(recs,
            now: now, otherEmpty: otherEmpty, gapsNamed: gapsNamed);
        _state = _ScreenState.ready;
        _changingChoices = false;
      });
      if (remember) _saveChoice();
    } catch (e) {
      debugPrint('OpportunitiesScreen: $e');
      if (!mounted || loadId != _loadId) return;
      _choiceNotSaved = remember;
      setState(() => _state = _ScreenState.error);
    }
  }

  /// Saves the choice on screen for the next visit. Not awaited: it
  /// catches its own errors.
  void _saveChoice() {
    if (_uid == null) return;
    _memory.saveRun(
      _uid!,
      goal: _goal,
      limit: _limit,
      analysisKey: _analysisKey,
      careerGoalId: _careerGoalId,
      howMany: widget.asksHowMany,
    );
  }

  /// Pull to refresh: reads the analysis and the opportunities again and
  /// ranks them with the same choice, keeping the list on screen meanwhile.
  /// A new analysis asks again, as when the screen opens. The spinner ends
  /// with the refresh, or earlier when the setup page or the matching view
  /// opens.
  Future<void> _refresh() {
    final spinner = Completer<void>();
    _refreshSpinner = spinner;
    return Future.any([_refreshNow(), spinner.future]);
  }

  Future<void> _refreshNow() async {
    final loadId = ++_loadId;
    try {
      // Only an analysis that belongs to the current CV (and career goal)
      // counts. The part kept after a goal change has no career goal, and
      // must never reach the ranking.
      final analysis = await _userService.getValidLatestAnalysis();
      if (!mounted || loadId != _loadId) return;
      if (analysis == null ||
          CertificationSetupMemory.careerGoalIdOf(analysis) == null) {
        setState(_showNoAnalysis);
        return;
      }
      final sameAnalysis = _analysis != null &&
          CertificationSetupMemory.analysisKeyOf(analysis) == _analysisKey &&
          CertificationSetupMemory.careerGoalIdOf(analysis) == _careerGoalId;
      if (!sameAnalysis) {
        _catalog = null;
        _uid = _currentUid();
        final saved = _uid == null ? null : await _memory.load(_uid!);
        if (!mounted || loadId != _loadId) return;
        await _openWith(analysis, saved);
        return;
      }

      // Read at the same time, as in _findOpportunities.
      final levelFuture = _loadExperienceLevel(refresh: true);
      final catalog = await _opportunityService.getAll(forceRefresh: true);
      final level = await levelFuture;
      if (!mounted || loadId != _loadId) return;
      _analysis = analysis;
      _careerName = _careerNameOf(analysis);
      _catalog = catalog;

      final now = DateTime.now();
      final recs = await _rank(catalog, now: now, level: level);
      if (!mounted || loadId != _loadId) return;
      final otherEmpty = _listOf(recs).isEmpty &&
          _otherIsEmpty(catalog, now: now, level: level);
      final gapsNamed = _forGaps
          ? const <String, Set<String>>{}
          : _gapsNamedFor(catalog, now: now, level: level);
      final save = _choiceNotSaved;
      setState(() {
        _showRanking(recs,
            now: now, otherEmpty: otherEmpty, gapsNamed: gapsNamed);
        _state = _ScreenState.ready;
        _changingChoices = false;
      });
      // The results of a Find that failed: saved now, as Try Again would.
      if (save) {
        _choiceNotSaved = false;
        _saveChoice();
      }
    } catch (e) {
      debugPrint('OpportunitiesScreen: $e');
      if (!mounted || loadId != _loadId) return;
      // Keep the current list when only the refresh failed.
      if (_state == _ScreenState.ready) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not refresh opportunities. Check your connection.',
            ),
          ),
        );
        return;
      }
      setState(() => _state = _ScreenState.error);
    }
  }

  /// The profile experience level, as the certifications screen reads it.
  /// It only fine-tunes the order (opportunities above the user's level
  /// rank a little lower), so a failure or a slow network is not an error:
  /// after [_levelTimeout] the ranking goes on without it. Never throws.
  Future<String?> _loadExperienceLevel({required bool refresh}) async {
    if (_levelLoaded && !refresh) return _experienceLevel;
    try {
      final user = await _userService.getUser().timeout(_levelTimeout);
      _experienceLevel = user?['experienceLevel']?.toString();
      _levelLoaded = true;
    } catch (e) {
      debugPrint('OpportunitiesScreen: experience level not loaded: $e');
    }
    return _experienceLevel;
  }

  /// Same as the certifications screen: the saved name, or the name of the
  /// career goal id.
  String _careerNameOf(Map<String, dynamic> analysis) {
    final savedName = analysis['careerGoalName']?.toString().trim();
    if (savedName != null && savedName.isNotEmpty) return savedName;
    final goalId = analysis['careerGoalId']?.toString() ?? '';
    return ProfileOptions.careerGoals[goalId] ?? '';
  }

  Future<void> _openCareerAnalysis() async {
    // A pull to refresh that is still running is dropped: the screen loads
    // again on return.
    _loadId++;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CareerAnalysisScreen()),
    );
    if (!mounted) return;
    _recs = null;
    _load();
  }

  void _openDetails(OpportunityMatch match) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OpportunityDetailsScreen(
          match: match,
          careerGoalName: _careerName,
          goal: _goal,
          otherSkills: _otherSkills(match),
        ),
      ),
    );
  }

  // In a "Strengthen my skills" result the recommender's gap fields hold
  // the current skills (OpportunityRecommender.strengthenInput). These read
  // them as "the chosen skills", so no line calls current skills gaps.

  /// The chosen skills a match works on, best covered first.
  List<String> _chosenSkills(OpportunityMatch match) =>
      match.gapSkillsByCoverage;

  /// The skills of the other list it also names: the current skills for
  /// the gaps, the gaps for the current skills. A gap is named only when
  /// "Close my skill gaps" names it for the same opportunity.
  List<String> _otherSkills(OpportunityMatch match) {
    if (_forGaps) return match.currentSkills;
    final named = _gapsNamedById[match.opportunity.id] ?? const <String>{};
    return [
      for (final gap in match.currentSkills)
        if (named.contains(gap)) gap,
    ];
  }

  /// The chosen skills the ranking considered.
  List<String> _chosenConsidered(OpportunityRecommendations recs) =>
      recs.skillGaps;

  /// The chosen skills no open opportunity works on.
  List<String> _chosenUncovered(OpportunityRecommendations recs) =>
      recs.uncoveredGaps;

  String get _chosenLabel => _forGaps
      ? OpportunityLabels.coversGapsLabel
      : OpportunityLabels.buildsOnLabel;

  String get _otherLabel => _forGaps
      ? OpportunityLabels.buildsOnLabel
      : OpportunityLabels.coversGapsLabel;

  // ---------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    // After "Change", the system back gesture returns to the results instead
    // of closing the screen.
    return PopScope(
      canPop: !_canReturnToResults,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canReturnToResults) _backToResults();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: _state == _ScreenState.loading
              ? Center(
                  child: CircularProgressIndicator(
                    color: AppColors.tealText,
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.teal,
                  backgroundColor: AppColors.softBackground,
                  onRefresh: _refresh,
                  notificationPredicate: (notification) =>
                      _canRefresh &&
                      defaultScrollNotificationPredicate(notification),
                  child: CustomScrollView(
                    controller: _scrollController,
                    // The bounce is for pull to refresh. The setup page and
                    // the matching view scroll like the Certification
                    // Recommender's.
                    physics: _canRefresh
                        ? const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          )
                        : null,
                    slivers: [
                      _padded(
                        _buildHeader(),
                        // The back button's 48 dp touch area is taller than
                        // the title (29), so the top space and the gap under
                        // the header are 9.5 less than before
                        // ((48 - 29) / 2). It is also wider than the arrow,
                        // so the header starts 13.5 further left than the
                        // page. The arrow, the title and the page stay where
                        // they were.
                        padding: const EdgeInsets.fromLTRB(6.5, 6.5, 20, 18.5),
                      ),
                      ..._buildContent(),
                      const SliverToBoxAdapter(child: SizedBox(height: 30)),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  /// A normal widget as a sliver, with the page side padding.
  Widget _padded(
    Widget child, {
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 20),
  }) {
    return SliverToBoxAdapter(
      child: Padding(padding: padding, child: child),
    );
  }

  Widget _gap(double height) =>
      SliverToBoxAdapter(child: SizedBox(height: height));

  Widget _buildHeader() {
    return Row(
      children: [
        // A 48 dp touch area with a "Back" label for screen readers. The
        // row starts 13.5 left of the page ((48 - 21) / 2), so the arrow
        // lines up with the cards below and the whole area takes taps. The
        // title stays where it was, 13.5 after the area.
        IconButton(
          onPressed: _handleBack,
          tooltip: 'Back',
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.navyText,
            size: 21,
          ),
        ),
        const SizedBox(width: 13.5),
        Expanded(
          child: Text(
            'Opportunity Radar',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.navyText,
              fontSize: AppFontSize.sectionTitle,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildContent() {
    switch (_state) {
      case _ScreenState.noAnalysis:
        return [_padded(_buildNoAnalysis())];
      case _ScreenState.start:
        return [_padded(_buildStart())];
      case _ScreenState.matching:
        return [_padded(_buildMatching())];
      case _ScreenState.error:
        return [_padded(_buildError())];
      case _ScreenState.ready:
        return _buildReady();
      case _ScreenState.loading:
        return const [];
    }
  }

  // ---------------------------------------------------------
  // STATE: START (the Certification Recommender's setup page)
  // ---------------------------------------------------------
  Widget _buildStart() {
    final targets = _forGaps
        ? ContentBasedRecommender.skillGapsOf(_analysis!)
        : ContentBasedRecommender.currentSkillsOf(_analysis!);
    final n = targets.length;
    final what = _forGaps ? 'skill gap' : 'current skill';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _entrance(
          delay: 0,
          child: _buildHero(
            title: 'Find Opportunities That Fit You',
            text:
                'Masra compares your analysis and career goal with a catalog of open opportunities and shows how each one helps you.',
            badge: 'Based on your career goal',
            icon: Icons.track_changes_rounded,
          ),
        ),
        const SizedBox(height: 22),
        _entrance(
          delay: 80,
          child: _buildAnalysisCard(
            title: _careerName.isEmpty ? 'Your career goal' : _careerName,
            subtitle: n == 1
                ? '1 $what from your latest analysis'
                : '$n ${what}s from your latest analysis',
          ),
        ),
        const SizedBox(height: 26),
        _entrance(
          delay: 140,
          child: RecommenderChoices(
            goal: _goal,
            onGoal: _chooseGoal,
            gapsSubtitle: 'Learn what your career goal needs',
            skillsSubtitle: 'Prove and deepen what you know',
            limits: widget.asksHowMany ? CertificationSetupMemory.limits : null,
            limit: _limit,
            onLimit: _chooseLimit,
          ),
        ),
        const SizedBox(height: 26),
        _entrance(
          delay: 250,
          child: _buildPrimaryButton(
            label: 'Find Opportunities',
            onPressed: () => _findOpportunities(),
          ),
        ),
      ],
    );
  }

  Widget _buildAnalysisCard({
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(radius: AppRadii.card),
      child: Row(
        children: [
          _iconTile(Icons.document_scanner_outlined, size: 54, radius: AppRadii.medium, iconSize: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.label,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: AppFontSize.caption,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.lightTeal,
              borderRadius: BorderRadius.circular(AppRadii.small),
            ),
            child: Icon(
              Icons.check_rounded,
              color: AppColors.tealText,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // STATE: MATCHING (short loading view after the button, or when the
  // results open straight away)
  // ---------------------------------------------------------
  Widget _buildMatching() {
    return Padding(
      padding: const EdgeInsets.only(top: 90),
      child: Center(
        child: Column(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                color: AppColors.tealText,
                strokeWidth: 3.5,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              _forGaps
                  ? 'Matching opportunities to your skill gaps'
                  : 'Matching opportunities to your skills',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.navyText,
                fontSize: AppFontSize.listTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This only takes a moment.',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: AppFontSize.body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // STATE: NO ANALYSIS
  // ---------------------------------------------------------
  Widget _buildNoAnalysis() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _entrance(
          delay: 0,
          child: _buildHero(
            title: 'Start With Your AI Career Analysis',
            text:
                'Opportunity recommendations are built from your skill gaps and your career goal, so Masra needs your AI Career Analysis results first.',
            badge: 'Based on your career goal',
            icon: Icons.document_scanner_outlined,
          ),
        ),
        const SizedBox(height: 22),
        _entrance(
          delay: 80,
          child: _buildInfoCard(
            icon: Icons.document_scanner_outlined,
            title: 'AI Career Analysis required',
            subtitle:
                'Analyze your CV to unlock training programs, bootcamps and hackathons that match you.',
          ),
        ),
        const SizedBox(height: 26),
        _entrance(
          delay: 140,
          child: _buildPrimaryButton(
            label: 'Go to AI Career Analysis',
            onPressed: _openCareerAnalysis,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------
  // STATE: ERROR
  // ---------------------------------------------------------
  Widget _buildError() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _entrance(
          delay: 0,
          child: _buildErrorBox(
            'We could not load your opportunities. Check your connection and try again.',
          ),
        ),
        const SizedBox(height: 20),
        _entrance(
          delay: 60,
          child: _buildPrimaryButton(
            label: 'Try Again',
            onPressed: _analysis == null ? _load : () => _findOpportunities(),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------
  // STATE: READY
  // ---------------------------------------------------------
  List<Widget> _buildReady() {
    final recs = _recs!;
    final shown = _shown;
    // With "How many?" on, "Showing X of Y" counts after the filters.
    final total = widget.asksHowMany ? _filteredCount : _listed.length;

    return [
      _padded(
        _entrance(
          delay: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your Opportunity Matches',
                style: TextStyle(
                  color: AppColors.navyText,
                  fontSize: AppFontSize.featureTitle,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _forGaps
                    ? 'Opportunities that close your skill gaps for your career goal.'
                    : OpportunityLabels.strengthenSubtitle,
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: AppFontSize.body,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
      _gap(24),
      _padded(
        _entrance(
          delay: 40,
          child: YourChoicesRow(
            summary: OpportunitySetupMemory.choicesSummary(
              _goal,
              _limit,
              howMany: widget.asksHowMany,
            ),
            onChange: _openChangeChoices,
            // One choice is shown while "How many?" is off.
            label: widget.asksHowMany
                ? YourChoicesRow.twoChoicesLabel
                : YourChoicesRow.oneChoiceLabel,
          ),
        ),
      ),
      _gap(22),
      _padded(_entrance(delay: 80, child: _buildSummaryCard(recs))),
      // Nothing works on the chosen skills: a short message, no filters.
      // Pull to refresh still works here.
      if (_listed.isEmpty) ...[
        _gap(22),
        _padded(_buildNothingListed(recs)),
      ] else ...[
        _gap(24),
        SliverToBoxAdapter(
          child: _entrance(delay: 100, child: _buildFilters(recs)),
        ),
        _padded(_buildShowingRow(shown.length, total)),
        if (shown.isEmpty)
          _padded(
            _buildInfoCard(
              icon: Icons.filter_alt_off_rounded,
              title: 'Nothing matches these filters',
              subtitle: 'Try another type or source, or clear the filters.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            // Built lazily: only the cards on screen are created.
            sliver: SliverList.builder(
              itemCount: shown.length,
              itemBuilder: (context, index) =>
                  _buildCard(shown[index], animate: index < 4),
            ),
          ),
      ],
    ];
  }

  /// The message when nothing works on the chosen skills: the Certification
  /// Recommender's card. It suggests the other choice only when that one
  /// has results.
  Widget _buildNothingListed(OpportunityRecommendations recs) {
    final noSkills = _chosenConsidered(recs).isEmpty;
    final String title;
    final String subtitle;
    if (noSkills) {
      title = _forGaps ? 'No skill gaps found' : 'No skills found';
      subtitle = _otherChoiceEmpty
          ? 'Replace your CV or change your career goal and run a new analysis to get updated opportunity matches.'
          : (_forGaps
              ? OpportunityLabels.tryStrengthenText
              : 'Tap Change and choose Close my skill gaps to learn what your career goal needs.');
    } else {
      title = _forGaps
          ? 'No opportunity covers your gaps yet'
          : OpportunityLabels.strengthenNothingTitle;
      subtitle = _otherChoiceEmpty
          ? 'We keep adding new ones.'
          : (_forGaps
              ? OpportunityLabels.strengthenInsteadText
              : 'We keep adding new ones. For now, tap Change and choose Close my skill gaps to learn what your career goal needs.');
    }
    return _buildInfoCard(
      icon: Icons.info_outline_rounded,
      title: title,
      subtitle: subtitle,
    );
  }

  Widget _buildSummaryCard(OpportunityRecommendations recs) {
    final count = _listed.length;
    final considered = _chosenConsidered(recs).length;
    final uncovered = _chosenUncovered(recs);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(radius: AppRadii.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconTile(Icons.track_changes_rounded, size: 43, radius: AppRadii.small),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Based on your analysis',
                      style: TextStyle(
                        color: AppColors.navyText,
                        fontSize: AppFontSize.label,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _careerName.isEmpty ? 'Your career goal' : _careerName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: AppFontSize.caption,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _stat(
                    '$count',
                    count == 1
                        ? 'matching opportunity'
                        : 'matching opportunities',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _stat(
                    '$considered',
                    _forGaps
                        ? (considered == 1
                            ? 'skill gap considered'
                            : 'skill gaps considered')
                        : (considered == 1
                            ? 'current skill considered'
                            : 'current skills considered'),
                  ),
                ),
              ],
            ),
          ),
          // A skill with nothing in the catalogue is named, so it does not
          // silently disappear from the list. When nothing is listed, the
          // message under this card says it instead.
          if (uncovered.isNotEmpty && _listed.isNotEmpty) ...[
            const SizedBox(height: 14),
            _summaryNote(
              _forGaps
                  ? 'No opportunity in our catalog covers ${joinWithAnd(uncovered)} yet.'
                  // Current-skill lists are long: three names, then "N more".
                  : OpportunityLabels.strengthenNoteText(
                      joinShortWithAnd(uncovered),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  /// A small grey note with an info icon, under the summary numbers.
  Widget _summaryNote(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            Icons.info_outline_rounded,
            color: AppColors.secondaryText,
            size: 16,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: AppColors.secondaryText,
              fontSize: AppFontSize.caption,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.lightTeal.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: AppColors.tealText,
              fontSize: AppFontSize.heroTitle,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: AppColors.secondaryNavyText,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // FILTER CHIPS
  // ---------------------------------------------------------
  Widget _buildFilters(OpportunityRecommendations recs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _choiceLabel('Type'),
        ),
        // 4 less than before: each chip has 4 dp of touch area above it
        const SizedBox(height: 6),
        _chipRow([
          _filterChip(
            label: 'All',
            icon: Icons.apps_rounded,
            selected: _type == null,
            onTap: () => _chooseType(null),
          ),
          for (final type in _typesOf(recs))
            _filterChip(
              label: type,
              icon: OpportunityLabels.typeIcon(type),
              selected: _type == type,
              onTap: () => _chooseType(type),
            ),
        ]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _choiceLabel('Source'),
        ),
        const SizedBox(height: 6),
        _chipRow([
          _filterChip(
            label: 'All sources',
            selected: _source == null,
            onTap: () => _chooseSource(null),
          ),
          for (final source in _sourcesOf(recs))
            _filterChip(
              label: source,
              selected: _source == source,
              onTap: () => _chooseSource(source),
            ),
        ]),
      ],
    );
  }

  /// A horizontal row of chips that scrolls when it is too wide.
  Widget _chipRow(List<Widget> chips) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            chips[i],
          ],
        ],
      ),
    );
  }

  Widget _choiceLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        color: AppColors.navyText,
        fontSize: AppFontSize.label,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        // The chip looks 40 dp tall; the 4 dp above and below it are part of
        // its touch area, which is 48 dp tall.
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.navy : AppColors.softBackground,
              borderRadius: BorderRadius.circular(AppRadii.field),
              border: Border.all(
                color: selected ? AppColors.navy : AppColors.lightGray,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    color: selected ? AppColors.onBrand : AppColors.tealText,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? AppColors.onBrand : AppColors.navyText,
                    fontSize: AppFontSize.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShowingRow(int shown, int total) {
    final filtered = _type != null || _source != null;
    // 48 dp tall with or without "Clear Filters", so the list does not jump
    // when the link appears. The row also gives the space above and below it.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing $shown of $total',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: AppFontSize.body,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (filtered)
            // Its own node, so screen readers hear "Clear Filters, button"
            // and not the "Showing" text with it.
            Semantics(
              container: true,
              button: true,
              child: GestureDetector(
                onTap: _clearFilters,
                behavior: HitTestBehavior.opaque,
                // A 48 x 48 dp touch area around the short link
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Clear Filters',
                    style: TextStyle(
                      color: AppColors.tealText,
                      fontSize: AppButtonMetrics.textLabelSize,
                      fontWeight: AppButtonMetrics.labelWeight,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // OPPORTUNITY CARD
  // ---------------------------------------------------------
  Widget _buildCard(OpportunityMatch match, {bool animate = false}) {
    final o = match.opportunity;
    final cost = OpportunityLabels.cost(o);

    final card = _PressableCard(
      onTap: () => _openDetails(match),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: _cardDecoration(radius: AppRadii.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _typeBadge(o.type),
                if (o.sourceLabel.isNotEmpty) _sourceTag(o.sourceLabel),
                if (cost != null) _costPill(cost, free: o.isFree == true),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    o.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.navyText,
                      fontSize: AppFontSize.listTitle,
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.secondaryText,
                  size: 24,
                ),
              ],
            ),
            if (o.providerLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                o.providerLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 12),
            _buildDateLine(o),
            if (o.location.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _iconLine(Icons.place_outlined, o.location.trim()),
            ],
            const SizedBox(height: 14),
            _buildWhyBox(match),
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: animate ? _entrance(delay: 0, child: card) : card,
    );
  }

  /// The one date line of a card.
  ({String text, IconData icon, bool urgent}) _dateInfo(Opportunity o) {
    final deadline = o.registrationDeadline;
    if (deadline != null) {
      final days = o.daysLeft(_now);
      final date = OpportunityLabels.date(deadline);
      if (days == 0) {
        return (
          text: 'Last day to register · $date',
          icon: Icons.alarm_rounded,
          urgent: true,
        );
      }
      return (
        text: days == null
            ? 'Register by $date'
            : 'Register by $date · ${OpportunityLabels.daysLeft(days)}',
        icon: Icons.event_available_rounded,
        urgent: OpportunityLabels.isUrgent(days),
      );
    }

    // Without a deadline, an open event has not started yet.
    final start = o.startDate;
    if (start != null) {
      return (
        text: 'Starts ${OpportunityLabels.date(start)}',
        icon: Icons.event_rounded,
        urgent: false,
      );
    }
    final end = o.endDate;
    if (end != null) {
      return (
        text: 'Ends ${OpportunityLabels.date(end)}',
        icon: Icons.event_rounded,
        urgent: false,
      );
    }

    final duration = o.duration.trim();
    return (
      text: duration.isEmpty
          ? 'Always available · self-paced'
          : 'Always available · self-paced · $duration',
      icon: Icons.all_inclusive_rounded,
      urgent: false,
    );
  }

  Widget _buildDateLine(Opportunity o) {
    final info = _dateInfo(o);
    final color = info.urgent
        ? OpportunityLabels.urgentText
        : AppColors.secondaryNavyText;

    final line = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            info.icon,
            color: info.urgent ? color : AppColors.tealText,
            size: 16,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            info.text,
            style: TextStyle(
              color: color,
              fontSize: AppFontSize.caption,
              fontWeight: info.urgent ? FontWeight.w800 : FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
      ],
    );

    if (!info.urgent) return line;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadii.small),
      ),
      child: line,
    );
  }

  Widget _iconLine(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, color: AppColors.tealText, size: 16),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.secondaryText,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWhyBox(OpportunityMatch match) {
    final baseStyle = TextStyle(
      color: AppColors.secondaryNavyText,
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w500,
      height: 1.5,
    );
    final boldStyle = baseStyle.copyWith(
      color: AppColors.navyText,
      fontWeight: FontWeight.w700,
    );

    Widget reason(String label, List<String> items) {
      final list = OpportunityLabels.shortList(items);
      return Text.rich(
        TextSpan(
          style: baseStyle,
          children: [
            TextSpan(text: label),
            TextSpan(text: list.shown, style: boldStyle),
            if (list.more > 0) TextSpan(text: ' +${list.more} more'),
          ],
        ),
      );
    }

    final chosen = _chosenSkills(match);
    final other = _otherSkills(match);
    final lines = <Widget>[
      // Best covered first, so a passing mention falls into "+N more".
      if (chosen.isNotEmpty) reason(_chosenLabel, chosen),
      if (match.goalRelated)
        _careerName.isEmpty
            ? Text('Related to your career goal.', style: baseStyle)
            : Text.rich(
                TextSpan(
                  style: baseStyle,
                  children: [
                    const TextSpan(text: 'Related to your career goal: '),
                    TextSpan(text: _careerName, style: boldStyle),
                  ],
                ),
              ),
      if (other.isNotEmpty) reason(_otherLabel, other),
    ];
    if (lines.isEmpty) {
      lines.add(Text('Matches your career goal.', style: baseStyle));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.lightTeal.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.lightbulb_outline_rounded,
              color: AppColors.tealText,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < lines.length; i++) ...[
                  if (i > 0) const SizedBox(height: 4),
                  lines[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeBadge(String type) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.lightTeal,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            OpportunityLabels.typeIcon(type),
            color: AppColors.tealText,
            size: 14,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              type,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.secondaryNavyText,
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceTag(String source) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.lightGray),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.public_rounded,
            color: AppColors.secondaryText,
            size: 13,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              source,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costPill(String text, {required bool free}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: free
            ? AppColors.gold.withValues(alpha: 0.22)
            : AppColors.softBackground,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: free ? Colors.transparent : AppColors.lightGray,
        ),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AppColors.navyText,
          fontSize: AppFontSize.caption,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // SMALL PIECES (same look as the certifications screen)
  // ---------------------------------------------------------
  BoxDecoration _cardDecoration({required double radius}) {
    return BoxDecoration(
      color: AppColors.softBackground,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: AppColors.lightGray),
      boxShadow: AppShadows.card,
    );
  }

  Widget _iconTile(
    IconData icon, {
    required double size,
    required double radius,
    double iconSize = 23,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.lightTeal,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: AppColors.tealText, size: iconSize),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(radius: AppRadii.card),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconTile(icon, size: 54, radius: AppRadii.medium, iconSize: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.label,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: AppFontSize.caption,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHero({
    required String title,
    required String text,
    required String badge,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.extraLarge),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.lightTeal.withValues(alpha: 0.72),
            AppColors.softBackground,
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -36,
            right: -25,
            child: Container(
              width: 125,
              height: 125,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.teal.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            bottom: -46,
            left: -32,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.tealText.withValues(alpha: 0.10),
                  width: 18,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: AppColors.navyText,
                          fontSize: AppFontSize.heroTitle,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1.16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        text,
                        style: TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: AppFontSize.body,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.softBackground,
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.track_changes_rounded,
                              color: AppColors.tealText,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                badge,
                                style: TextStyle(
                                  color: AppColors.tealText,
                                  fontSize: AppFontSize.caption,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _buildFloatingIcon(icon),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingIcon(IconData icon) {
    return AnimatedBuilder(
      animation: _iconController,
      builder: (context, child) {
        final t = _iconController.value * 2 * math.pi;
        return Transform.translate(
          offset: Offset(0, math.sin(t) * 5),
          child: Transform.rotate(
            angle: math.sin(t) * 0.04,
            child: child,
          ),
        );
      },
      child: Container(
        width: 61,
        height: 61,
        decoration: BoxDecoration(
          color: AppColors.softBackground,
          borderRadius: BorderRadius.circular(AppRadii.card),
          boxShadow: AppShadows.iconTile,
        ),
        child: Icon(icon, color: AppColors.tealText, size: 30),
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: double.infinity,
      height: AppButtonMetrics.primaryHeight,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppButtonMetrics.primaryRadius),
        gradient: LinearGradient(
          colors: [
            AppColors.navy,
            AppColors.secondaryNavy,
            AppColors.teal,
          ],
        ),
        boxShadow: AppShadows.buttonGlow,
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: AppColors.onBrand,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppButtonMetrics.primaryRadius),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: AppButtonMetrics.primaryLabelSize,
            fontWeight: AppButtonMetrics.labelWeight,
          ),
        ),
      ),
    );
  }

  Color get _errorText =>
      AppColors.isDark ? const Color(0xFFFF9A9A) : const Color(0xFFB84545);

  Widget _buildErrorBox(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.isDark
            ? const Color(0xFF3A1F24)
            : const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: _errorText,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: _errorText,
                fontSize: AppFontSize.body,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entrance({
    required Widget child,
    required int delay,
    double offsetY = 18,
  }) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 520 + delay),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final progress =
            ((value * 1000 - delay) / (1000 - delay)).clamp(0.0, 1.0);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, offsetY * (1 - progress)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// A card that shrinks slightly while it is pressed.
class _PressableCard extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;

  const _PressableCard({required this.onTap, required this.child});

  @override
  State<_PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<_PressableCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
