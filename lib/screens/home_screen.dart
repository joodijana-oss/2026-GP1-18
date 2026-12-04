import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_button_metrics.dart';
import '../theme/app_radii.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';
import '../services/user_service.dart';
import '../services/certification_service.dart';
import '../services/content_based_recommender.dart';
import '../widgets/home_avatar.dart';

import 'profile_screen.dart';
import 'explore_screen.dart';
import '../features/community/community_screen.dart';
import '../features/career_analysis/career_analysis_screen.dart';
import '../features/learning_roadmap/learning_roadmap_screen.dart';
import '../features/project_discovery/project_discovery_screen.dart';
import '../features/mock_interview/mock_interview_screen.dart';
import '../features/cv_improvement/cv_improvement_screen.dart';
import '../features/job_match/job_match_screen.dart';
import '../features/certifications/certifications_screen.dart';
import '../features/certifications/certification_details_screen.dart';
import '../features/certifications/held_certifications.dart';
import '../features/heatmap/heatmap_screen.dart';
import '../widgets/soon_badge.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin {
  late AnimationController _backgroundController;
  late AnimationController _entranceController;

  // ============================================================
  // TEMPORARY DATA
  // لاحقاً هذه البيانات تجي من Backend / Database / AI Model
  // ============================================================

  // الاسم الأول لليوزر المسجل دخول (فاضي أثناء التحميل أو إذا ما فيه اسم)
  String userName = '';

  final int readinessScore = 72;

  // 0 Analyze
  // 1 Develop
  // 2 Build
  // 3 Prepare
  // 0 until the user has a career analysis (also while loading / on error)
  int currentJourneyStage = 0;

  // "Recommended for You": certifications from the Certification
  // Recommender (same results as the Certifications screen).
  List<RecommendationItem> recommendations = [];
  bool _recommendationsLoading = true;

  // false = no AI Career Analysis for the current CV yet
  bool _hasAnalysis = false;

  // true = loading the recommendations failed (offline, Firestore error)
  bool _recommendationsError = false;

  // How many certifications Home shows (the rest are in "See all")
  static const int _maxHomeRecommendations = 3;

  @override
  void initState() {
    super.initState();

    // نفس فكرة الحركة الهادئة الموجودة في صفحات البداية
    _backgroundController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);

    // دخول عناصر الصفحة
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();

    _loadUserName();
    _loadJourneyStage();
    _loadRecommendations();
  }

  // Top certifications for the user's skill gaps (same matching as the
  // Certifications screen, calculated on the phone).
  Future<void> _loadRecommendations() async {
    try {
      final userService = UserService();
      final analysis = await userService.getValidLatestAnalysis();

      if (analysis == null) {
        if (!mounted) return;
        setState(() {
          _hasAnalysis = false;
          _recommendationsError = false;
          recommendations = [];
          _recommendationsLoading = false;
        });
        return;
      }

      final catalog = await CertificationService().getAll();
      final careerName = analysis['careerGoalName']?.toString() ?? '';
      final user = await userService.getUser();
      final result = recommendCertificationsNotHeld(
        const ContentBasedRecommender(),
        analysis: analysis,
        certifications: catalog,
        experienceLevel: user?['experienceLevel']?.toString(),
      );

      // Only certifications that cover a skill gap, as on the
      // Certifications screen.
      final matches = result.matched.take(_maxHomeRecommendations).toList();

      final items = matches.map((m) {
        final gaps = m.matchedSkills;
        return RecommendationItem(
          type: 'Certification',
          title: m.certification.name,
          provider: m.certification.issuer,
          reason: 'Covers: ${gaps.join(', ')}',
          icon: Icons.workspace_premium_rounded,
          // Tapping the card opens this certification's details
          destination: (_) => CertificationDetailsScreen(
            certification: m.certification,
            matchedSkills: gaps,
            levelFits: m.levelFits,
            careerName: careerName,
          ),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _hasAnalysis = true;
        _recommendationsError = false;
        recommendations = items;
        _recommendationsLoading = false;
      });
    } catch (e) {
      debugPrint('HOME LOAD RECOMMENDATIONS ERROR: $e');
      if (!mounted) return;
      setState(() {
        // Offline or a read failed: do not ask an analyzed user to analyze
        recommendations = [];
        _recommendationsError = true;
        _recommendationsLoading = false;
      });
    }
  }

  // Analysis saved for the current CV -> Analyze done, Develop is current.
  // Uses the same check as the Career Analysis screen, so after a CV
  // replace both screens ask for a new analysis.
  Future<void> _loadJourneyStage() async {
    try {
      final analysis = await UserService().getValidLatestAnalysis();

      if (!mounted) return;
      setState(() => currentJourneyStage = analysis != null ? 1 : 0);
    } catch (e) {
      debugPrint('HOME LOAD JOURNEY ERROR: $e');
    }
  }

  // "Your Next Step" card content, one per journey stage
  // (same order as currentJourneyStage).
  static final List<_NextStepContent> _nextSteps = [
    _NextStepContent(
      badge: 'Analyze',
      title: 'Analyze your readiness',
      description:
          'Discover your strengths and skill gaps for your target career path.',
      // Opens the page; "Analyze CV" on that page starts the analysis
      buttonLabel: 'Go to AI Career Analysis',
      destination: (_) => const CareerAnalysisScreen(),
    ),
    _NextStepContent(
      badge: 'Develop',
      title: 'Build your skills',
      description:
          'Based on your skill gaps, continue developing the skills needed for your career path.',
      buttonLabel: 'Continue',
      destination: (_) => const LearningRoadmapScreen(),
    ),
    _NextStepContent(
      badge: 'Build',
      title: 'Gain real experience',
      description:
          'Work on hands-on projects that showcase your skills and strengthen your portfolio.',
      buttonLabel: 'Find Projects',
      destination: (_) => const ProjectDiscoveryScreen(),
    ),
    _NextStepContent(
      badge: 'Prepare',
      title: 'Get job-ready',
      description:
          'Practice interviews and polish your profile so you are ready to apply with confidence.',
      buttonLabel: 'Practice Interview',
      destination: (_) => const MockInterviewScreen(),
    ),
  ];

  _NextStepContent get _currentNextStep =>
      _nextSteps[currentJourneyStage.clamp(0, _nextSteps.length - 1)];

  void _openNextStep() => _openScreen(_currentNextStep.destination);

  // Pushes a screen on top of Home (back returns here), then refreshes
  // the journey in case an analysis was run or the CV changed.
  Future<void> _openScreen(WidgetBuilder builder) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: builder),
    );

    _loadJourneyStage();
    _loadRecommendations();
  }

  // Opens Profile on top of Home. When the user comes back, the name, the
  // journey and the recommendations are loaded again in case they changed
  // there. The avatar reads the photo again by itself when Home is back on
  // top.
  Future<void> _openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ProfileScreen()),
    );

    _loadUserName();
    _loadJourneyStage();
    _loadRecommendations();
  }

  // Same as tapping "Explore" in the bottom nav (tabs replace each other)
  void _switchToExploreTab() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => const ExploreScreen(),
      ),
    );
  }

  void _showComingSoon() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Coming soon'),
        ),
      );
  }

  // Unlocked stages open their screen; locked ones explain why. A stage that
  // comes after a feature that is not built yet can never unlock, so it says
  // it is coming soon instead of asking the user to finish that feature.
  // Only stages 0 and 1 are ever set today, so when a later stage's feature
  // is built, real stage progress has to be saved and this rechecked.
  void _openJourneyStage(int stage) {
    if (stage > currentJourneyStage) {
      final previous = _nextSteps[stage - 1];
      final message = opensComingSoon(context, previous.destination)
          ? 'The ${_nextSteps[stage].badge} stage is coming soon.'
          : 'Complete ${previous.badge} first to unlock this stage.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(message),
          ),
        );
      return;
    }

    _openScreen(_nextSteps[stage].destination);
  }

  // Display only: first letter uppercase, stored name unchanged
  String get _displayName => userName.isEmpty
      ? userName
      : userName[0].toUpperCase() + userName.substring(1);

  // يجيب الاسم الأول من fullName (مثلاً "Sara Ahmed AlHarbi" -> "Sara")
  Future<void> _loadUserName() async {
    try {
      final user = await UserService().getUser();
      final fullName = user?['fullName']?.toString().trim() ?? '';
      final firstName =
          fullName.isEmpty ? '' : fullName.split(RegExp(r'\s+')).first;

      if (!mounted) return;
      setState(() => userName = firstName);
    } catch (e) {
      debugPrint('HOME LOAD USER ERROR: $e');
    }
  }

  @override
  void dispose() {
    _backgroundController.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  String get greeting {
    final hour = DateTime.now().hour;

    if (hour < 12) {
      return 'Good Morning';
    } else if (hour < 17) {
      return 'Good Afternoon';
    } else {
      return 'Good Evening';
    }
  }

  Widget _animatedSection({
    required Widget child,
    required double start,
    required double end,
  }) {
    final animation = CurvedAnimation(
      parent: _entranceController,
      curve: Interval(
        start,
        end,
        curve: Curves.easeOutCubic,
      ),
    );

    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.05),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      // Navigation ثابت تحت
      bottomNavigationBar: _buildBottomNavigation(),

      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _animatedSection(
                start: 0.00,
                end: 0.30,
                child: _buildTopSection(),
              ),

              const SizedBox(height: 28),

              _animatedSection(
                start: 0.10,
                end: 0.42,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildCareerJourney(),
                ),
              ),

              const SizedBox(height: 34),

              _animatedSection(
                start: 0.20,
                end: 0.55,
                child: _buildRecommendations(),
              ),

              const SizedBox(height: 36),

              _animatedSection(
                start: 0.30,
                end: 0.66,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildQuickActions(),
                ),
              ),

              const SizedBox(height: 36),

              _animatedSection(
                start: 0.42,
                end: 0.80,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildSaudiMarketInsight(),
                ),
              ),

              const SizedBox(height: 30),

              _animatedSection(
                start: 0.55,
                end: 1.00,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildExploreMasra(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TOP SECTION
  // ============================================================

  Widget _buildTopSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ======================================================
          // LOGO + NOTIFICATIONS + PROFILE
          // ======================================================

          Row(
            children: [
              Image.asset(
                'lib/assets/images/Logoo.png',
                // The logo is dark navy: show it in white on dark backgrounds.
                color: AppColors.isDark ? Colors.white : null,
                width: 108,
                height: 48,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return Text(
                    'Masra',
                    style: TextStyle(
                      color: AppColors.navyText,
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                    ),
                  );
                },
              ),

              const Spacer(),

              // The user's photo, or the first letter of the name. Opens Profile.
              HomeAvatar(
                initial: userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                onOpenProfile: _openProfile,
              ),
            ],
          ),

          const SizedBox(height: 25),

          Text(
            userName.isNotEmpty ? '$greeting, $_displayName' : greeting,
            style: TextStyle(
              color: AppColors.navyText,
              fontSize: AppFontSize.pageTitle,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            "Let's continue building your career.",
            style: TextStyle(
              color: AppColors.secondaryText,
              fontSize: AppFontSize.bodyLarge,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 23),

          // ======================================================
          // CAREER READINESS HERO CARD
          // ======================================================

          _buildCareerReadinessCard(),
        ],
      ),
    );
  }


  // ============================================================
  // CAREER READINESS
  // ============================================================

  Widget _buildCareerReadinessCard() {
    return AnimatedBuilder(
      animation: _backgroundController,
      builder: (context, child) {
        final value = _backgroundController.value;
        final step = _currentNextStep;

        // True when the button opens a feature that is not built yet
        final soon = opensComingSoon(context, step.destination);

        return Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.extraLarge),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.navy,
                AppColors.secondaryNavy,
                AppColors.teal,
              ],
            ),
            boxShadow: AppShadows.hero,
          ),
          child: Stack(
            children: [
              Positioned(
                right: -45 + (value * 10),
                top: -65 + (value * 12),
                child: Container(
                  width: 155,
                  height: 155,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.lightTeal.withValues(
                      alpha: 0.09,
                    ),
                  ),
                ),
              ),

              Positioned(
                left: -50,
                bottom: -70 + (value * 8),
                child: Container(
                  width: 135,
                  height: 135,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.lightTeal.withValues(
                        alpha: 0.07,
                      ),
                      width: 20,
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top row
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.onBrand.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(AppRadii.field),
                          ),
                          child: const Icon(
                            Icons.route_rounded,
                            color: AppColors.onBrand,
                            size: 27,
                          ),
                        ),

                        const SizedBox(width: 14),

                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Your Next Step',
                                style: TextStyle(
                                  color: AppColors.onBrand,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Keep moving forward in your career journey.',
                                style: TextStyle(
                                  color: Color(0xFFC7D6DF),
                                  fontSize: AppFontSize.caption,
                                ),
                              ),
                            ],
                          ),
                        ),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(
                              alpha: 0.18,
                            ),
                            borderRadius: BorderRadius.circular(AppRadii.card),
                          ),
                          child: Text(
                            step.badge,
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: AppFontSize.caption,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Main next step
                    Text(
                      step.title,
                      style: const TextStyle(
                        color: AppColors.onBrand,
                        fontSize: AppFontSize.heroTitle,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      step.description,
                      style: TextStyle(
                        color: AppColors.onBrand.withValues(
                          alpha: 0.76,
                        ),
                        fontSize: AppFontSize.caption,
                        height: 1.45,
                      ),
                    ),

                    // A "Soon" badge when the button opens a feature that
                    // is not built yet (light text for the navy card). The
                    // card isn't tapped as a whole, so screen readers hear
                    // "Coming soon" on the button instead of on the badge.
                    if (soon) ...[
                      const SizedBox(height: 8),
                      const ExcludeSemantics(child: SoonBadge(onBrand: true)),
                    ],

                    const SizedBox(height: 21),

                    Align(
                      alignment: Alignment.centerRight,
                      // Material + Ink so the ripple shows over the gradient
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                        onTap: _openNextStep,
                        borderRadius: BorderRadius.circular(16),
                        child: Ink(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.onBrand.withValues(
                              alpha: 0.11,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.onBrand.withValues(
                                alpha: 0.14,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // A long label wraps inside the card at large
                              // text instead of running off it.
                              Flexible(
                                child: Text(
                                  step.buttonLabel,
                                  semanticsLabel: soon
                                      ? '${step.buttonLabel}, Coming soon'
                                      : null,
                                  style: const TextStyle(
                                    color: AppColors.onBrand,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                color: AppColors.onBrand,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // CAREER JOURNEY
  // ============================================================

  Widget _buildCareerJourney() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          title: 'Your Career Journey',
          subtitle:
              'See where you are and what comes next.',
        ),

        const SizedBox(height: 18),

        Container(
          height: 385,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.softBackground,
            borderRadius: BorderRadius.circular(AppRadii.extraLarge),
            border: Border.all(
              color: AppColors.lightGray,
            ),
            boxShadow: AppShadows.card,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: CareerPathPainter(
                    stage: currentJourneyStage,
                  ),
                ),
              ),

              Positioned(
                left: 24,
                top: 28,
                // Unlocked stages open their screen; locked ones show a hint
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openJourneyStage(0),
                  child: JourneyNode(
                    title: 'Analyze',
                    subtitle: 'Understand\nyour readiness',
                    // The same icons as the features in Explore
                    icon: Icons.document_scanner_outlined,
                    state: _journeyState(0),
                  ),
                ),
              ),

              Positioned(
                right: 22,
                top: 105,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openJourneyStage(1),
                  child: JourneyNode(
                    title: 'Develop',
                    subtitle: 'Build your\nskills',
                    icon: Icons.account_tree_outlined,
                    state: _journeyState(1),
                  ),
                ),
              ),

              Positioned(
                left: 35,
                bottom: 78,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openJourneyStage(2),
                  child: JourneyNode(
                    title: 'Build',
                    subtitle: 'Gain real\nexperience',
                    icon: Icons.code_rounded,
                    state: _journeyState(2),
                  ),
                ),
              ),

              Positioned(
                right: 20,
                bottom: 24,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openJourneyStage(3),
                  child: JourneyNode(
                    title: 'Prepare',
                    subtitle: 'Get job-ready',
                    icon: Icons.chat_bubble_outline_rounded,
                    state: _journeyState(3),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  JourneyState _journeyState(int stage) {
    if (stage < currentJourneyStage) {
      return JourneyState.completed;
    }

    if (stage == currentJourneyStage) {
      return JourneyState.current;
    }

    return JourneyState.locked;
  }

  // ============================================================
  // RECOMMENDATIONS
  // ============================================================

  Widget _buildRecommendations() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Recommended for You',
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.sectionTitle,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ),

              TextButton(
                onPressed: () =>
                    _openScreen((_) => const CertificationsScreen()),
                child: Text(
                  'See All',
                  style: TextStyle(
                    color: AppColors.tealText,
                    fontSize: AppButtonMetrics.textLabelSize,
                    fontWeight: AppButtonMetrics.labelWeight,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        if (_recommendationsLoading)
          _recommendationsMessage(
            icon: Icons.hourglass_empty_rounded,
            text: 'Loading your recommendations...',
          )
        else if (_recommendationsError)
          _recommendationsMessage(
            icon: Icons.wifi_off_rounded,
            text: 'Could not load your recommendations. Check your connection.',
            buttonLabel: 'Try Again',
            onPressed: () {
              setState(() => _recommendationsLoading = true);
              _loadRecommendations();
            },
          )
        else if (!_hasAnalysis)
          _recommendationsMessage(
            icon: Icons.document_scanner_outlined,
            text: 'Analyze your CV to get certifications that fit your skill gaps.',
            buttonLabel: 'AI Career Analysis',
            onPressed: () =>
                _openScreen((_) => const CareerAnalysisScreen()),
          )
        else if (recommendations.isEmpty)
          _recommendationsMessage(
            icon: Icons.workspace_premium_outlined,
            text: 'No certifications to recommend for your skill gaps yet.',
          )
        else
        SizedBox(
          height: 205,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: recommendations.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: 14),
            itemBuilder: (context, index) {
              return _recommendationCard(
                recommendations[index],
                index,
              );
            },
          ),
        ),
      ],
    );
  }

  // Shown instead of the cards while loading, before the first analysis,
  // or when no certification covers a skill gap.
  Widget _recommendationsMessage({
    required IconData icon,
    required String text,
    String? buttonLabel,
    VoidCallback? onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.softBackground,
          borderRadius: BorderRadius.circular(AppRadii.large),
          border: Border.all(
            color: AppColors.tealText.withValues(alpha: 0.16),
          ),
        ),
        // The link's widest size depends on the row's width.
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The width the message and the link share: the row less the
            // icon and the two gaps.
            final shared = constraints.maxWidth - 46 - 14 - 8;
            final linkStyle = TextStyle(
              color: AppColors.tealText,
              fontSize: AppButtonMetrics.textLabelSize,
              fontWeight: AppButtonMetrics.labelWeight,
            );

            return Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.lightTeal.withValues(alpha: 0.60),
                    borderRadius: BorderRadius.circular(AppRadii.field),
                  ),
                  child: Icon(icon, color: AppColors.tealText, size: 23),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: AppFontSize.body,
                      height: 1.4,
                    ),
                  ),
                ),
                if (buttonLabel != null && onPressed != null) ...[
                  const SizedBox(width: 8),
                  // A short label such as "Try Again" takes only its own
                  // width and the message gets the rest. A long one gets at
                  // most half and wraps, so it does not squeeze the message
                  // or run off the card, but never less than its longest
                  // word plus the button's side padding (24 at normal text
                  // size, its largest), so no word is split.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.min(
                        shared,
                        math.max(
                          shared / 2,
                          _longestWordWidth(buttonLabel, linkStyle) + 24,
                        ),
                      ),
                    ),
                    child: TextButton(
                      onPressed: onPressed,
                      child: Text(
                        buttonLabel,
                        textAlign: TextAlign.center,
                        style: linkStyle,
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  // The width of the longest word of [label] at the phone's text size, as a
  // TextButton draws it (its text style is the theme's labelLarge with
  // [style] on top).
  double _longestWordWidth(String label, TextStyle style) {
    final buttonStyle =
        Theme.of(context).textTheme.labelLarge?.merge(style) ?? style;
    var longest = 0.0;
    for (final word in label.split(' ')) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: buttonStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      longest = math.max(longest, painter.width);
      painter.dispose();
    }
    return longest.ceilToDouble();
  }

  Widget _recommendationCard(
    RecommendationItem item,
    int index,
  ) {
    final bool goldAccent = index.isOdd;
    final destination =
        item.destination ?? _recommendationDestination(item.type);

    // A "Soon" badge when the card opens a feature that is not built yet.
    // The card has a fixed height, so the badge sits in the top row, where
    // there is free space, instead of on a new line under the text.
    final soon = opensComingSoon(context, destination);

    // Material + Ink so the ripple shows on top of the card color
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
      onTap: destination == null
          ? _showComingSoon
          : () => _openScreen(destination),
      borderRadius: BorderRadius.circular(AppRadii.large),
      splashColor: AppColors.teal.withValues(alpha: 0.12),
      highlightColor: AppColors.teal.withValues(alpha: 0.06),
      child: Ink(
        width: 242,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.softBackground,
          borderRadius: BorderRadius.circular(AppRadii.large),
          border: Border.all(
            color: goldAccent
                ? AppColors.gold.withValues(alpha: 0.25)
                : AppColors.tealText.withValues(alpha: 0.16),
          ),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: goldAccent
                        ? AppColors.gold.withValues(alpha: 0.12)
                        : AppColors.lightTeal.withValues(
                            alpha: 0.60,
                          ),
                    borderRadius: BorderRadius.circular(AppRadii.field),
                  ),
                  child: Icon(
                    item.icon,
                    color: goldAccent
                        ? AppColors.goldText
                        : AppColors.tealText,
                    size: 23,
                  ),
                ),

                if (soon) const SizedBox(width: 10),

                // The Soon badge and the type label sit at the right end.
                // At very large text sizes the label ends with "..."
                // instead of running past the edge of the card.
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (soon) ...[
                        const SoonBadge(),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          item.type.toUpperCase(),
                          style: TextStyle(
                            color: goldAccent
                                ? AppColors.goldText
                                : AppColors.tealText,
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const Spacer(),

            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.navyText,
                fontSize: AppFontSize.listTitle,
                height: 1.25,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              item.provider,
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w500,
              ),
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 13,
                  color: AppColors.tealText,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    item.reason,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: AppFontSize.caption,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  // Each recommendation type opens the matching Explore feature
  WidgetBuilder? _recommendationDestination(String type) {
    switch (type) {
      case 'Course':
        return (_) => const LearningRoadmapScreen();
      case 'Certification':
        return (_) => const CertificationsScreen();
      case 'Project':
        return (_) => const ProjectDiscoveryScreen();
      default:
        return null;
    }
  }

  // ============================================================
  // QUICK ACTIONS
  // ============================================================

  Widget _buildQuickActions() {
    final actions = [
      QuickActionItem(
        // Names the page it opens, on two lines like "Practice\nInterview"
        title: 'AI Career\nAnalysis',
        icon: Icons.document_scanner_outlined,
        destination: (_) => const CareerAnalysisScreen(),
      ),
      QuickActionItem(
        title: 'Improve CV',
        icon: CVImprovementScreen.icon,
        destination: (_) => const CVImprovementScreen(),
      ),
      QuickActionItem(
        title: 'Match a Job',
        icon: Icons.work_outline_rounded,
        destination: (_) => const JobMatchScreen(),
      ),
      QuickActionItem(
        title: 'Practice\nInterview',
        icon: Icons.chat_bubble_outline_rounded,
        destination: (_) => const MockInterviewScreen(),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          title: 'Quick Actions',
          subtitle:
              'Jump directly into the tools you need.',
        ),

        const SizedBox(height: 20),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(
            actions.length,
            (index) {
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right:
                        index == actions.length - 1 ? 0 : 10,
                  ),
                  child: _quickAction(
                    actions[index],
                    index,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // Pushed on top of Home, so back returns here with the bottom nav intact
  void _openQuickAction(QuickActionItem action) {
    final destination = action.destination;

    if (destination == null) {
      _showComingSoon();
      return;
    }

    _openScreen(destination);
  }

  Widget _quickAction(
    QuickActionItem action,
    int index,
  ) {
    final radius = BorderRadius.circular(AppRadii.card);

    // A "Soon" badge under the label when the tile opens a feature that is
    // not built yet
    final soon = opensComingSoon(context, action.destination);

    return Column(
      children: [
        // Shadow outside, Material + Ink inside so the ripple shows
        // on top of the card color and is clipped to the rounded corners
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: AppShadows.card,
          ),
          child: Material(
            color: AppColors.softBackground,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: AppColors.lightGray,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openQuickAction(action),
              splashColor: AppColors.teal.withValues(alpha: 0.12),
              highlightColor: AppColors.teal.withValues(alpha: 0.06),
              child: SizedBox(
                height: 70,
                width: double.infinity,
                child: Center(
                  child: Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: index == 2
                          ? AppColors.gold.withValues(alpha: 0.11)
                          : AppColors.lightTeal.withValues(
                              alpha: 0.55,
                            ),
                      borderRadius: BorderRadius.circular(AppRadii.small),
                    ),
                    child: Icon(
                      action.icon,
                      color: index == 2
                          ? AppColors.gold
                          : AppColors.tealText,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 9),

        // The label (and its badge) is tappable too, like before. Every
        // label is at least two lines tall, so the badges line up whether
        // the label takes one line ("Match a Job") or two ("Practice
        // Interview"). It still grows with large system text.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openQuickAction(action),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.textScalerOf(context)
                          .scale(AppFontSize.caption) *
                      1.25 *
                      2,
                ),
                child: Text(
                  action.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
              if (soon) ...[
                const SizedBox(height: 5),
                const SoonBadge(small: true),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // SAUDI MARKET INSIGHT
  // ============================================================

  Widget _buildSaudiMarketInsight() {
    // The screen the "Explore Market" link opens, and whether it is built yet
    const marketScreen = HeatmapScreen();
    final marketSoon = isComingSoon(marketScreen);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          title: 'Saudi Market Insight',
          subtitle:
              'See what the local job market is looking for.',
        ),

        const SizedBox(height: 18),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(21),
          decoration: BoxDecoration(
            color: AppColors.softBackground,
            borderRadius: BorderRadius.circular(AppRadii.extraLarge),
            border: Border.all(
              color: AppColors.tealText.withValues(alpha: 0.18),
            ),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 49,
                    height: 49,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.secondaryNavy,
                          AppColors.teal,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(AppRadii.field),
                    ),
                    // The Job Demand Heatmap's icon: "Explore Market"
                    // opens it
                    child: const Icon(
                      Icons.map_outlined,
                      color: AppColors.onBrand,
                      size: 25,
                    ),
                  ),

                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Technology roles are in demand',
                          style: TextStyle(
                            color: AppColors.navyText,
                            fontSize: AppFontSize.label,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Saudi Arabia',
                          style: TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: AppFontSize.caption,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(
                        alpha: 0.12,
                      ),
                      borderRadius: BorderRadius.circular(AppRadii.card),
                    ),
                    child: Text(
                      'HIGH',
                      style: TextStyle(
                        color: AppColors.goldText,
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 21),

              Text(
                'Skills employers are looking for',
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w500,
                ),
              ),

              const SizedBox(height: 11),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _marketSkill('Cybersecurity'),
                  _marketSkill('Cloud'),
                  _marketSkill('Python'),
                  _marketSkill('Data'),
                ],
              ),

              const SizedBox(height: 6),

              // Job Demand Heatmap = the Saudi market feature in Explore
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                onTap: () => _openScreen((_) => marketScreen),
                borderRadius: BorderRadius.circular(AppRadii.small),
                // 48 dp tall so the short link is easy to tap. The gap above
                // is smaller by the same amount, so the text stays in place.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Explore Market',
                        semanticsLabel: marketSoon
                            ? 'Explore Market, Coming soon'
                            : null,
                        style: TextStyle(
                          color: AppColors.tealText,
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_rounded,
                        color: AppColors.tealText,
                        size: 17,
                      ),
                    ],
                  ),
                ),
              ),
              ),

              // A "Soon" badge on its own line under the link while the
              // market feature is not built yet. Screen readers hear
              // "Coming soon" on the link instead of on the badge.
              if (marketSoon) ...[
                const ExcludeSemantics(child: SoonBadge()),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _marketSkill(String name) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: AppColors.lightTeal.withValues(
          alpha: 0.43,
        ),
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Text(
        name,
        style: TextStyle(
          color: AppColors.secondaryNavyText,
          fontSize: AppFontSize.caption,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ============================================================
  // EXPLORE MASRA
  // ============================================================

  Widget _buildExploreMasra() {
    return AnimatedBuilder(
      animation: _backgroundController,
      builder: (context, _) {
        final value = _backgroundController.value;

        return Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.secondaryNavy,
                AppColors.navy,
                AppColors.teal,
              ],
            ),
            borderRadius: BorderRadius.circular(AppRadii.extraLarge),
            boxShadow: AppShadows.hero,
          ),
          child: Stack(
            children: [
              Positioned(
                right: -55 + (value * 10),
                top: -55,
                child: Container(
                  width: 145,
                  height: 145,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.lightTeal.withValues(
                      alpha: 0.08,
                    ),
                  ),
                ),
              ),

              Positioned(
                right: 45,
                bottom: -68 + (value * 6),
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color:
                          AppColors.onBrand.withValues(alpha: 0.05),
                      width: 18,
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(23),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 5,
                          height: 29,
                          decoration: BoxDecoration(
                            color: AppColors.gold,
                            borderRadius:
                                BorderRadius.circular(AppRadii.card),
                          ),
                        ),
                        const SizedBox(width: 11),
                        const Text(
                          'Explore Masra',
                          style: TextStyle(
                            color: AppColors.onBrand,
                            fontSize: AppFontSize.sectionTitle,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 13),

                    Text(
                      'Discover all the tools built to guide, develop, and prepare your career.',
                      style: TextStyle(
                        color: AppColors.onBrand.withValues(
                          alpha: 0.72,
                        ),
                        fontSize: AppFontSize.body,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 21),

                    ElevatedButton(
                      onPressed: _switchToExploreTab,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.onGold,
                        elevation: 0,
                        padding: AppButtonMetrics.goldPadding,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppButtonMetrics.goldRadius,
                          ),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View All Features',
                            style: TextStyle(
                              fontSize: AppButtonMetrics.goldLabelSize,
                              fontWeight: AppButtonMetrics.labelWeight,
                            ),
                          ),
                          SizedBox(width: 9),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget _sectionTitle({
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.sectionTitle,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),

        const SizedBox(height: 5),

        Text(
          subtitle,
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: AppFontSize.caption,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // BOTTOM NAVIGATION
  // ============================================================

  Widget _buildBottomNavigation() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.softBackground,
        border: Border(
          top: BorderSide(
            color: AppColors.lightGray.withValues(alpha: 0.8),
          ),
        ),
        boxShadow: AppShadows.bottomBar,
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              // ==================================================
              // HOME
              // ==================================================

              _navItem(
                icon: Icons.home_rounded,
                label: 'Home',
                selected: true,
                onTap: () {},
              ),

              // ==================================================
              // EXPLORE
              // ==================================================

              _navItem(
                icon: Icons.explore_outlined,
                label: 'Explore',
                selected: false,
                onTap: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ExploreScreen(),
                    ),
                  );
                },
              ),

              // ==================================================
              // COMMUNITY
              // ==================================================

              _navItem(
                icon: Icons.people_outline_rounded,
                label: 'Community',
                selected: false,
                // Community opens on top of Home, so going back
                // returns here.
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          const CommunityScreen(),
                    ),
                  );
                },
              ),

              // ==================================================
              // PROFILE
              // ==================================================

              _navItem(
                icon: Icons.person_outline_rounded,
                label: 'Profile',
                selected: false,
                onTap: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ProfileScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
  clipBehavior: Clip.none,
  children: [
    AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: selected
            ? AppColors.lightTeal.withValues(
                alpha: 0.58,
              )
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Icon(
        icon,
        size: 24,
        color: selected
            ? AppColors.tealText
            : AppColors.secondaryText,
      ),
    ),

    if (selected)
      Positioned(
        top: -4,
        right: 2,
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: AppColors.gold,
            shape: BoxShape.circle,
          ),
        ),
      ),
  ],
),

            const SizedBox(height: 3),

            Text(
              label,
              style: TextStyle(
                color: selected
                    ? AppColors.tealText
                    : AppColors.secondaryText,
                fontSize: AppFontSize.caption,
                fontWeight: selected
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// DATA MODELS
// ============================================================

class RecommendationItem {
  final String type;
  final String title;
  final String provider;
  final String reason;
  final IconData icon;

  // The screen the card opens. null = the default screen for [type].
  final WidgetBuilder? destination;

  const RecommendationItem({
    required this.type,
    required this.title,
    required this.provider,
    required this.reason,
    required this.icon,
    this.destination,
  });
}

class _NextStepContent {
  final String badge;
  final String title;
  final String description;
  final String buttonLabel;
  final WidgetBuilder destination;

  const _NextStepContent({
    required this.badge,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.destination,
  });
}

class QuickActionItem {
  final String title;
  final IconData icon;

  // null = screen not built yet -> "Coming soon" SnackBar
  final WidgetBuilder? destination;

  const QuickActionItem({
    required this.title,
    required this.icon,
    this.destination,
  });
}

// ============================================================
// JOURNEY
// ============================================================

enum JourneyState {
  completed,
  current,
  locked,
}

class JourneyNode extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final JourneyState state;

  const JourneyNode({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final bool completed =
        state == JourneyState.completed;

    final bool current =
        state == JourneyState.current;

    final Color mainColor = completed
        ? AppColors.teal
        : current
            ? AppColors.gold
            : AppColors.mediumGray;

    return SizedBox(
      width: 125,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 450),
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: completed
                  ? AppColors.lightTeal.withValues(alpha: 0.62)
                  : current
                      ? AppColors.gold.withValues(alpha: 0.13)
                      : AppColors.lightGray.withValues(alpha: 0.65),
              shape: BoxShape.circle,
              border: Border.all(
                color: mainColor.withValues(
                  alpha: current ? 0.75 : 0.25,
                ),
                width: current ? 2 : 1,
              ),
              boxShadow: current ? AppShadows.journeyGlow : null,
            ),
            child: Icon(
              completed
                  ? Icons.check_rounded
                  : current
                      ? icon
                      : Icons.lock_outline_rounded,
              color: mainColor,
              size: 24,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            title,
            style: TextStyle(
              color: current || completed
                  ? AppColors.navyText
                  : AppColors.secondaryText,
              fontSize: AppFontSize.bodyLarge,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 2),

          Text(
            subtitle,
            style: TextStyle(
              color: AppColors.secondaryText,
              fontSize: AppFontSize.caption,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CUSTOM JOURNEY PATH
// ============================================================

class CareerPathPainter extends CustomPainter {
  final int stage;

  CareerPathPainter({
    required this.stage,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();

    path.moveTo(52, 55);

    path.cubicTo(
      size.width * 0.38,
      30,
      size.width * 0.72,
      45,
      size.width - 58,
      125,
    );

    path.cubicTo(
      size.width - 25,
      185,
      size.width * 0.72,
      225,
      size.width * 0.34,
      245,
    );

    path.cubicTo(
      size.width * 0.10,
      260,
      size.width * 0.38,
      350,
      size.width - 62,
      325,
    );

    // ============================================================
    // CURRENT PROGRESS
    // ============================================================

    double progress;

    switch (stage) {
      case 0:
        progress = 0.05;
        break;

      case 1:
        progress = 0.35;
        break;

      case 2:
        progress = 0.68;
        break;

      case 3:
        progress = 1.0;
        break;

      default:
        progress = 0;
    }

    // ============================================================
    // COMPLETED PART
    // الجزء المنجز من الرحلة
    // ============================================================

    final progressPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          AppColors.secondaryNavy,
          AppColors.teal,
        ],
      ).createShader(
        Rect.fromLTWH(
          0,
          0,
          size.width,
          size.height,
        ),
      )
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // ============================================================
    // FUTURE PATH
    // الجزء المتبقي من الرحلة
    // ============================================================

    final futurePaint = Paint()
      ..color = AppColors.mediumGray.withValues(alpha: 0.38)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final metric in path.computeMetrics()) {
      final completedLength = metric.length * progress;

      // ----------------------------
      // Draw completed path
      // ----------------------------

      if (completedLength > 0) {
        final completedPath = metric.extractPath(
          0,
          completedLength,
        );

        canvas.drawPath(
          completedPath,
          progressPaint,
        );
      }

      // ----------------------------
      // Draw dashed future path
      // ----------------------------

      double distance = completedLength + 8;

      while (distance < metric.length) {
        final dashEnd = (distance + 9).clamp(
          0.0,
          metric.length,
        );

        final dashPath = metric.extractPath(
          distance,
          dashEnd,
        );

        canvas.drawPath(
          dashPath,
          futurePaint,
        );

        // المسافة بين كل dash والثاني
        distance += 18;
      }
    }
  }

  @override
  bool shouldRepaint(
    covariant CareerPathPainter oldDelegate,
  ) {
    return oldDelegate.stage != stage;
  }
}