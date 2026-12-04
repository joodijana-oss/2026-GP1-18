import 'dart:math' as math;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/career_analysis_pipeline.dart';
import '../../services/career_path_service.dart';
import '../../services/claude_service.dart';
import '../../services/job_market_service.dart';
import '../../services/user_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_button_metrics.dart';
import '../../theme/app_radii.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/soon_badge.dart';
import '../learning_roadmap/learning_roadmap_screen.dart';

class CareerAnalysisScreen extends StatefulWidget {
  const CareerAnalysisScreen({super.key});

  @override
  State<CareerAnalysisScreen> createState() =>
      _CareerAnalysisScreenState();
}

class _CareerAnalysisScreenState extends State<CareerAnalysisScreen>
    with SingleTickerProviderStateMixin {
  final UserService _userService = UserService();
  final ClaudeService _claudeService = ClaudeService();
  final CareerPathService _careerPathService = CareerPathService();
  final JobMarketService _jobMarketService = JobMarketService();

  bool _isLoading = true;
  bool _isAnalyzing = false;
  bool _showResults = false;

  int _analysisStep = 0;

  String? _cvText;
  String? _cvFileName;
  String? _errorMessage;

  // When the CV in _cvText was uploaded. Saved with the analysis, so an
  // analysis of a CV that has been replaced since is not saved.
  Object? _cvUploadedAt;

  late final AnimationController _iconController;

  List<String> _strengths = [];
  List<String> _skillGaps = [];

  final List<String> _analysisSteps = [
    'Reading your CV',
    'Analyzing Saudi job-market data',
    'Preparing your career insights',
  ];

  @override
  void initState() {
    super.initState();

    _iconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat();

    _loadCareerAnalysisPage();
  }

  @override
  void dispose() {
    _iconController.dispose();
    super.dispose();
  }

  // =========================================================
  // LOAD PAGE
  // =========================================================

  Future<void> _loadCareerAnalysisPage() async {
    try {
      final userData = await _userService.getUser();
      final cvText = await _userService.getCvText();
      final validAnalysis =
          await _userService.getValidLatestAnalysis();

      if (!mounted) return;

      final cvData = userData?['cv'];

      setState(() {
        _cvText = cvText;
        _cvUploadedAt = cvData is Map ? cvData['uploadedAt'] : null;

        if (cvData is Map && cvData['fileName'] != null) {
          _cvFileName = cvData['fileName'].toString();
        }

        if (validAnalysis != null) {
          _strengths = List<String>.from(
            validAnalysis['strengths'] ?? [],
          );

          _skillGaps = List<String>.from(
            validAnalysis['skillGaps'] ?? [],
          );

          _showResults = true;
        } else {
          _strengths = [];
          _skillGaps = [];
          _showResults = false;
        }

        _isLoading = false;
      });
    } catch (e) {
      debugPrint('LOAD CAREER ANALYSIS ERROR: $e');

      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage =
            'Could not load your career analysis.';
      });
    }
  }

  // =========================================================
  // ANALYZE CV
  // =========================================================

  Future<void> _analyzeCv() async {
    if (_cvText == null || _cvText!.trim().isEmpty) {
      setState(() {
        _errorMessage =
            'No CV found. Please upload your CV first.';
      });
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _showResults = false;
      _analysisStep = 0;
      _errorMessage = null;
    });

    try {
      // 1) Career goal
      final userData = await _userService.getUser();

      final careerGoalId =
          userData?['careerGoalId']?.toString().trim();

      if (careerGoalId == null || careerGoalId.isEmpty) {
        throw Exception(
          'Career goal is missing from the user profile.',
        );
      }

      final careerName =
          await _careerPathService.getCareerName(careerGoalId);

      // 2) Relevant jobs from Masra dataset
      final relevantJobs =
          await _jobMarketService.getRelevantJobs(
        careerGoalId,
        limit: 20,
      );

      // 3) to 7) The AI steps: read the CV, read the job postings, find
      // the skill gaps. They live in the pipeline, with their fallbacks.
      const settings = AnalysisSettings.app;

      final pipeline = CareerAnalysisPipeline(
        _claudeService,
        settings: settings,
        names: settings.isOriginal
            ? null
            : await _loadCatalogueNames(),
      );

      // Leaving the screen while the CV or the job postings are being
      // read stops the analysis, with nothing saved (AnalysisCancelled).
      final finalAnalysis = await pipeline.run(
        cvText: _cvText!,
        careerGoalId: careerGoalId,
        careerName: careerName,
        jobs: relevantJobs,
        onStep: (step) {
          if (mounted) setState(() => _analysisStep = step);
        },
        isCancelled: () => !mounted,
      );

      final marketJobCount = relevantJobs.length;
      final currentSkills = finalAnalysis['currentSkills'];
      final targetSkills = finalAnalysis['targetSkills'];
      final skillGaps = finalAnalysis['skillGaps'];

      // 8) Save
      await _saveAnalysis(finalAnalysis);

      if (!mounted) return;

      // 9) Show results
      setState(() {
        _analysisStep = 3;
        _strengths = List<String>.from(
          finalAnalysis['strengths'] ?? [],
        );
        _skillGaps = List<String>.from(
          finalAnalysis['skillGaps'] ?? [],
        );
        _isAnalyzing = false;
        _showResults = true;
      });

      debugPrint('================================');
      debugPrint('CAREER ANALYSIS SUCCESS');
      debugPrint('Career Goal: $careerName');
      debugPrint('Relevant Jobs: $marketJobCount');
      debugPrint('Current Skills: $currentSkills');
      debugPrint('Market Target Skills: $targetSkills');
      debugPrint('Skill Gaps: $skillGaps');
      debugPrint('================================');
    } on AnalysisCancelled {
      // The user left the screen: nothing to show and nothing saved.
      return;
    } catch (e) {
      debugPrint('CAREER ANALYSIS ERROR: $e');

      if (!mounted) return;

      setState(() {
        _isAnalyzing = false;
        _errorMessage =
            'Could not analyze your CV. Please try again.';
      });
    }
  }

  /// Saves the analysis. The fields the pipeline adds are optional, so
  /// when the database refuses them (its rules may list the allowed
  /// fields) the analysis is saved once more without them: the user keeps
  /// the result ([CareerAnalysisPipeline.saveWithFallback]).
  ///
  /// When the CV or the career goal changed while the analysis was running,
  /// the save throws [OutdatedResultsException] and nothing is saved.
  Future<void> _saveAnalysis(
    Map<String, dynamic> analysis,
  ) {
    return CareerAnalysisPipeline.saveWithFallback(
      analysis,
      save: (a) => _userService.saveLatestAnalysis(
        a,
        analyzedCvUploadedAt: _cvUploadedAt,
      ),
      isRefusal: (error) =>
          error is FirebaseException && error.code == 'permission-denied',
    );
  }

  /// The skill tags of the bundled opportunities, read once per app run.
  static List<String>? _opportunityTags;

  /// The skill names the app knows, for the pipeline. The opportunities
  /// file (about 0.5 MB) is decoded away from the main isolate, so the
  /// loading animation keeps running, and it is not kept in the asset
  /// cache: only its tags are kept, for the next analysis. When the file
  /// cannot be read, the names of the synonym table are used.
  Future<CatalogueNames> _loadCatalogueNames() async {
    try {
      var tags = _opportunityTags;
      if (tags == null) {
        final text = await rootBundle.loadString(
          'lib/assets/data/Masra_Opportunities.json',
          cache: false,
        );
        tags = await compute<String, List<String>>(
          CatalogueNames.opportunityTagsFromJson,
          text,
        );
        _opportunityTags = tags;
      }
      return CatalogueNames(opportunityTags: tags);
    } catch (_) {
      return CatalogueNames();
    }
  }

  bool get _hasCv =>
      _cvText != null && _cvText!.trim().isNotEmpty;

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _isLoading
            ? Center(
                child: CircularProgressIndicator(
                  color: AppColors.tealText,
                ),
              )
            : SingleChildScrollView(
                // The back button's 48 dp touch area is taller than the
                // title (29), so the top space and the gap under the
                // header are 9.5 less than before ((48 - 29) / 2). It is
                // also wider than the arrow, so the page starts 13.5
                // further left and the content under the header gets it
                // back. The arrow, the title and the page stay where they
                // were.
                padding: const EdgeInsets.fromLTRB(
                  6.5,
                  6.5,
                  20,
                  30,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 18.5),
                    Padding(
                      padding: const EdgeInsets.only(left: 13.5),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 480),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0.03, 0.05),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: _buildCurrentContent(),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildCurrentContent() {
    if (_isAnalyzing) {
      return KeyedSubtree(
        key: const ValueKey('analyzing'),
        child: _buildAnalyzingContent(),
      );
    }

    if (_showResults) {
      return KeyedSubtree(
        key: const ValueKey('results'),
        child: _buildResultsContent(),
      );
    }

    return KeyedSubtree(
      key: const ValueKey('start'),
      child: _buildStartContent(),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        // A 48 dp touch area with a "Back" label for screen readers. The
        // row starts 13.5 left of the page ((48 - 21) / 2), so the arrow
        // lines up with the cards below and the whole area takes taps. The
        // title stays where it was, 13.5 after the area.
        IconButton(
          onPressed: () => Navigator.pop(context),
          tooltip: 'Back',
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.navyText,
            size: 21,
          ),
        ),
        const SizedBox(width: 13.5),
        Text(
          'AI Career Analysis',
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.sectionTitle,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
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
            ((value * 1000 - delay) / (1000 - delay))
                .clamp(0.0, 1.0);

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

  // =========================================================
  // START CONTENT — FINAL UI
  // =========================================================

  Widget _buildStartContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _entrance(
          delay: 0,
          child: _buildHeroSection(),
        ),
        const SizedBox(height: 22),
        _entrance(
          delay: 80,
          child: _buildCvCard(),
        ),
        const SizedBox(height: 24),
        _entrance(
          delay: 130,
          child: Text(
            'Your analysis will focus on',
            style: TextStyle(
              color: AppColors.navyText,
              fontSize: AppFontSize.listTitle,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _entrance(
                  delay: 170,
                  child: _buildInsightCard(
                    title: 'Strengths',
                    subtitle: 'What stands out in your CV',
                    icon: Icons.star_outline_rounded,
                    isStar: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _entrance(
                  delay: 240,
                  child: _buildInsightCard(
                    title: 'Skill Gaps',
                    subtitle:
                        'Based on your career goal and market demand',
                    icon: Icons.trending_up_rounded,
                    isStar: false,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 16),
          _buildErrorMessage(),
        ],
        const SizedBox(height: 26),
        _entrance(
          delay: 310,
          child: _buildAnalyzeButton(),
        ),
      ],
    );
  }

  Widget _buildHeroSection() {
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
                        'Understand your CV with AI',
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
                        'Discover what stands out in your CV and which skills can bring you closer to your career goal.',
                        style: TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: AppFontSize.body,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 15),
                      const _CareerGoalBadge(),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedBuilder(
                  animation: _iconController,
                  builder: (context, child) {
                    final movement = math.sin(
                          _iconController.value * 2 * math.pi,
                        ) *
                        5;

                    final rotation = math.sin(
                          _iconController.value * 2 * math.pi,
                        ) *
                        0.04;

                    return Transform.translate(
                      offset: Offset(0, movement),
                      child: Transform.rotate(
                        angle: rotation,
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
                    child: Icon(
                      Icons.document_scanner_outlined,
                      color: AppColors.tealText,
                      size: 30,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isStar,
  }) {
    return _PressableInsightCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      isStar: isStar,
      controller: _iconController,
    );
  }

  // =========================================================
  // CV CARD
  // =========================================================

  Widget _buildCvCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.softBackground,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: AppColors.lightGray,
        ),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.lightTeal,
              borderRadius: BorderRadius.circular(AppRadii.medium),
            ),
            child: Icon(
              Icons.description_rounded,
              color: AppColors.tealText,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _hasCv
                      ? (_cvFileName ?? 'Uploaded CV')
                      : 'No CV uploaded',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.label,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _hasCv
                      ? 'Ready for analysis'
                      : 'Upload your CV before starting.',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: AppFontSize.caption,
                  ),
                ),
              ],
            ),
          ),
          if (_hasCv)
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
                size: 20,
              ),
            ),
        ],
      ),
    );
  }

  // =========================================================
  // ANALYZING
  // =========================================================

  Widget _buildAnalyzingContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Analyzing your CV',
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.heroTitle,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Masra is comparing your CV with relevant Saudi job-market data.',
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: AppFontSize.bodyLarge,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 28),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.softBackground,
            borderRadius: BorderRadius.circular(AppRadii.large),
            border: Border.all(color: AppColors.lightGray),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            children: [
              _buildAnalyzingIcon(),
              const SizedBox(height: 20),
              Text(
                'Building your insights',
                style: TextStyle(
                  color: AppColors.navyText,
                  fontSize: AppFontSize.cardTitle,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'This may take a few moments.',
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: AppFontSize.caption,
                ),
              ),
              const SizedBox(height: 24),
              ...List.generate(
                _analysisSteps.length,
                (index) => _buildAnalysisStep(
                  index,
                  _analysisSteps[index],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAnalyzingIcon() {
    return AnimatedBuilder(
      animation: _iconController,
      builder: (context, child) {
        final pulse = 1 +
            math.sin(
                  _iconController.value * 2 * math.pi,
                ) *
                0.04;

        return Transform.scale(
          scale: pulse,
          child: Transform.rotate(
            angle: _iconController.value * 0.3,
            child: child,
          ),
        );
      },
      child: Container(
        width: 74,
        height: 74,
        decoration: BoxDecoration(
          color: AppColors.lightTeal,
          borderRadius: BorderRadius.circular(AppRadii.large),
        ),
        child: Icon(
          Icons.document_scanner_outlined,
          color: AppColors.tealText,
          size: 34,
        ),
      ),
    );
  }

  Widget _buildAnalysisStep(
    int index,
    String text,
  ) {
    final isCompleted = _analysisStep > index;
    final isCurrent = _analysisStep == index;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: isCurrent
            ? AppColors.lightTeal.withValues(alpha: 0.45)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: isCompleted
                ? Icon(
                    Icons.check_circle_rounded,
                    key: const ValueKey('done'),
                    color: AppColors.tealText,
                    size: 23,
                  )
                : isCurrent
                    ? SizedBox(
                        key: const ValueKey('loading'),
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: AppColors.tealText,
                          strokeWidth: 2.2,
                        ),
                      )
                    : const Icon(
                        Icons.radio_button_unchecked_rounded,
                        key: ValueKey('waiting'),
                        color: AppColors.onBrandMuted,
                        size: 22,
                      ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: isCompleted || isCurrent
                    ? AppColors.navyText
                    : AppColors.secondaryText,
                fontSize: AppFontSize.bodyLarge,
                fontWeight: isCurrent
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // RESULTS
  // =========================================================

  Widget _buildResultsContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _entrance(
          delay: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your Career Insights',
                style: TextStyle(
                  color: AppColors.navyText,
                  fontSize: AppFontSize.featureTitle,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'See what stands out in your CV and what to develop next.',
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: AppFontSize.body,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        _entrance(
          delay: 100,
          child: _buildExpandableResultCard(
            title: 'Strengths',
            icon: Icons.star_outline_rounded,
            items: _strengths,
            isStar: true,
          ),
        ),
        const SizedBox(height: 18),
        _entrance(
          delay: 180,
          child: _buildExpandableResultCard(
            title: 'Skill Gaps',
            icon: Icons.trending_up_rounded,
            items: _skillGaps,
            isStar: false,
          ),
        ),
        const SizedBox(height: 26),
        _entrance(
          delay: 260,
          child: _buildNextStepCard(),
        ),
        const SizedBox(height: 20),
        _entrance(
          delay: 330,
          child: _buildRoadmapButton(),
        ),
      ],
    );
  }

  Widget _buildExpandableResultCard({
    required String title,
    required IconData icon,
    required List<String> items,
    required bool isStar,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
      ),
      child: Material(
        color: AppColors.softBackground,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(
            color: AppColors.lightGray,
          ),
        ),
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 7,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(
            18,
            0,
            18,
            18,
          ),
          iconColor: AppColors.tealText,
          collapsedIconColor: AppColors.secondaryText,
          leading: Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: AppColors.lightTeal,
              borderRadius: BorderRadius.circular(AppRadii.field),
            ),
            child: AnimatedBuilder(
              animation: _iconController,
              builder: (context, child) {
                final movement = isStar
                    ? math.sin(
                          _iconController.value * 2 * math.pi,
                        ) *
                        2.5
                    : math.cos(
                          _iconController.value * 2 * math.pi,
                        ) *
                        2.5;

                final rotation = isStar
                    ? math.sin(
                          _iconController.value * 2 * math.pi,
                        ) *
                        0.07
                    : 0.0;

                return Transform.translate(
                  offset: Offset(0, movement),
                  child: Transform.rotate(
                    angle: rotation,
                    child: child,
                  ),
                );
              },
              child: Icon(
                icon,
                color: AppColors.tealText,
                size: 23,
              ),
            ),
          ),
          title: Text(
            title,
            style: TextStyle(
              color: AppColors.navyText,
              fontSize: AppFontSize.cardTitle,
              fontWeight: FontWeight.w800,
            ),
          ),
          children: items.isEmpty
              ? [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'No items found.',
                        style: TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: AppFontSize.body,
                        ),
                      ),
                    ),
                  ),
                ]
              : List.generate(
                  items.length,
                  (index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Container(
                            margin:
                                const EdgeInsets.only(top: 7),
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              items[index],
                              style: TextStyle(
                                color:
                                    AppColors.secondaryNavyText,
                                fontSize: AppFontSize.body,
                                height: 1.45,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  // The learning roadmap is not built yet. When it leaves comingSoonScreens
  // (lib/widgets/soon_badge.dart), the badge and the spoken "Coming soon"
  // go away by themselves.
  bool get _roadmapSoon => isComingSoon(const LearningRoadmapScreen());

  Widget _buildNextStepCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.lightTeal.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.softBackground,
              borderRadius: BorderRadius.circular(AppRadii.small),
            ),
            child: Icon(
              Icons.account_tree_outlined,
              color: AppColors.tealText,
              size: 22,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ready for your next step?',
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.listTitle,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Turn your skill gaps into a personalized learning roadmap built around your career goal.',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: AppFontSize.body,
                    height: 1.5,
                  ),
                ),

                // A "Soon" badge, as on Home's "Your Next Step" card. The
                // card isn't tapped as a whole, so screen readers hear
                // "Coming soon" on the button instead of on the badge.
                if (_roadmapSoon) ...[
                  const SizedBox(height: 8),
                  const ExcludeSemantics(child: SoonBadge()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // BUTTONS
  // =========================================================

  Widget _buildAnalyzeButton() {
    final isDisabled = !_hasCv || _isAnalyzing;

    return Container(
      width: double.infinity,
      // At least 60 dp tall, and taller with a large system font, so the
      // label is never cut off.
      constraints: const BoxConstraints(
        minHeight: AppButtonMetrics.primaryMinHeight,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppButtonMetrics.primaryRadius),
        gradient: LinearGradient(
          colors: isDisabled
              ? [
                  AppColors.mediumGray,
                  AppColors.mediumGray,
                ]
              : [
                  AppColors.navy,
                  AppColors.secondaryNavy,
                  AppColors.teal,
                ],
        ),
        boxShadow: isDisabled ? [] : AppShadows.buttonGlow,
      ),
      child: ElevatedButton(
        onPressed: isDisabled ? null : _analyzeCv,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: AppColors.onBrand,
          disabledForegroundColor: AppColors.onBrand,
          // Less than the theme's 16 dp above and below the label, so the
          // button stays 60 tall up to a larger text size.
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppButtonMetrics.primaryRadius),
          ),
        ),
        child: const Text(
          'Analyze CV',
          style: TextStyle(
            fontSize: AppButtonMetrics.primaryLabelSize,
            fontWeight: AppButtonMetrics.labelWeight,
          ),
        ),
      ),
    );
  }

  Widget _buildRoadmapButton() {
    return Container(
      width: double.infinity,
      // At least 60 dp tall, and taller with a large system font, so the
      // label is never cut off.
      constraints: const BoxConstraints(
        minHeight: AppButtonMetrics.primaryMinHeight,
      ),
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
        // Opens the roadmap page straight away. It is not built yet, so
        // there is nothing to confirm or create.
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LearningRoadmapScreen()),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: AppColors.onBrand,
          // Less than the theme's 16 dp above and below the label, so the
          // button stays 60 tall up to a larger text size.
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppButtonMetrics.primaryRadius),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Flexible: with a large system font the label wraps instead
            // of overflowing the button.
            Flexible(
              child: Text(
                'Create My Roadmap',
                semanticsLabel:
                    _roadmapSoon ? 'Create My Roadmap, Coming soon' : null,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: AppButtonMetrics.primaryLabelSize,
                  fontWeight: AppButtonMetrics.labelWeight,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFB84545),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(
                color: Color(0xFFB84545),
                fontSize: AppFontSize.body,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// SMALL BADGE INSIDE HERO
// =========================================================

class _CareerGoalBadge extends StatelessWidget {
  const _CareerGoalBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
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
          Text(
            'Based on your career goal',
            style: TextStyle(
              color: AppColors.tealText,
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// PRESSABLE INSIGHT CARD
// =========================================================

class _PressableInsightCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isStar;
  final AnimationController controller;

  const _PressableInsightCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isStar,
    required this.controller,
  });

  @override
  State<_PressableInsightCard> createState() =>
      _PressableInsightCardState();
}

class _PressableInsightCardState
    extends State<_PressableInsightCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
      },
      onTapCancel: () {
        setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: Container(
          height: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.softBackground,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: AppColors.lightGray,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.lightTeal,
                  borderRadius: BorderRadius.circular(AppRadii.small),
                ),
                child: AnimatedBuilder(
                  animation: widget.controller,
                  builder: (context, child) {
                    final movement = widget.isStar
                        ? math.sin(
                              widget.controller.value *
                                  2 *
                                  math.pi,
                            ) *
                            2.5
                        : math.cos(
                              widget.controller.value *
                                  2 *
                                  math.pi,
                            ) *
                            2.5;

                    final rotation = widget.isStar
                        ? math.sin(
                              widget.controller.value *
                                  2 *
                                  math.pi,
                            ) *
                            0.08
                        : 0.0;

                    return Transform.translate(
                      offset: Offset(0, movement),
                      child: Transform.rotate(
                        angle: rotation,
                        child: child,
                      ),
                    );
                  },
                  child: Icon(
                    widget.icon,
                    color: AppColors.tealText,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                widget.title,
                style: TextStyle(
                  color: AppColors.navyText,
                  fontSize: AppFontSize.bodyLarge,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.subtitle,
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: AppFontSize.caption,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
