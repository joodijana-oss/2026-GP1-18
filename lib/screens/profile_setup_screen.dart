import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:flutter/cupertino.dart';

import 'package:flutter/material.dart';

import '../services/user_service.dart';

import '../utils/cv_validator.dart';

import '../constants/profile_options.dart';

import '../theme/app_colors.dart';

import '../theme/app_button_metrics.dart';

import '../theme/app_radii.dart';

import '../theme/app_shadows.dart';

import '../theme/app_text_styles.dart';

import '../widgets/log_out_dialog.dart';

import 'home_screen.dart';

import 'signup_screen.dart';

class ProfileSetupScreen extends StatefulWidget {

  const ProfileSetupScreen({super.key});

  @override

  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();

}

class _ProfileSetupScreenState extends State<ProfileSetupScreen>

    with SingleTickerProviderStateMixin {

  // =========================================================

  // FORM KEYS

  // =========================================================

  final _academicFormKey = GlobalKey<FormState>();

  final _careerFormKey = GlobalKey<FormState>();

  // =========================================================

  // CONTROLLERS

  // =========================================================

  String? selectedUniversity;

  String? selectedMajor;

  // Month + year only (day is always 1)
  DateTime? selectedGraduationDate;

  // =========================================================

  // SELECTED VALUES

  // =========================================================

  String? selectedDegree;

  String? selectedGraduationStatus;

  String? selectedCareerGoalId;

  String? selectedExperienceLevel;

  // =========================================================

  // CV DATA

  // =========================================================

  Uint8List? selectedCvBytes;

  String? selectedCvName;

  String? selectedCvText;

  int? selectedCvSize;

  int? selectedCvPages;

  // Validation error shown inside the upload card
  String? cvError;

  // =========================================================

  // PAGE STATE

  // =========================================================

  int currentStep = 0;

  bool isPickingCv = false;

  // True while the picked file is being validated
  bool isCheckingCv = false;

  bool isSaving = false;

  final ScrollController _scrollController = ScrollController();

  // =========================================================

  // BACKGROUND ANIMATION

  // =========================================================

  late AnimationController _backgroundController;

  late Animation<double> _backgroundAnimation;

  // =========================================================

  // OPTIONS

  // =========================================================

  // INIT

  // =========================================================

  @override

  void initState() {

  super.initState();

  _backgroundController = AnimationController(

    vsync: this,

    duration: const Duration(seconds: 5),

  )..repeat(reverse: true);

  _backgroundAnimation = CurvedAnimation(

    parent: _backgroundController,

    curve: Curves.easeInOut,

  );

}

  // =========================================================

  // DISPOSE

  // =========================================================

  @override

  void dispose() {

    _backgroundController.dispose();

    _scrollController.dispose();

    super.dispose();

  }

  // =========================================================

  // SHOW MESSAGE

  // =========================================================

  void showMessage(

    String message, {

    bool isError = false,

  }) {

    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(

      SnackBar(

        behavior: SnackBarBehavior.floating,

        backgroundColor: AppColors.softBackground,

        elevation: 8,

        margin: const EdgeInsets.fromLTRB(20, 0, 20, 22),

        padding: const EdgeInsets.symmetric(

          horizontal: 16,

          vertical: 14,

        ),

        shape: RoundedRectangleBorder(

          borderRadius: BorderRadius.circular(AppRadii.row),

        ),

        content: Row(

          children: [

            Container(

              width: 38,

              height: 38,

              decoration: BoxDecoration(

                // An error uses the same red as every other error on
                // Setup, on a tint of it, so the icon reads in dark mode too

                color: isError

                    ? AppColors.errorText.withValues(alpha: 0.10)

                    : const Color(0xFFE4F6EF),

                borderRadius: BorderRadius.circular(AppRadii.small),

              ),

              child: Icon(

                isError

                    ? Icons.error_outline_rounded

                    : Icons.check_rounded,

                color: isError

                    ? AppColors.errorText

                    : const Color(0xFF23966F),

                size: 22,

              ),

            ),

            const SizedBox(width: 13),

            Expanded(

              child: Text(

                message,

                style: TextStyle(

                  color: AppColors.navyText,

                  fontSize: AppFontSize.body,

                  fontWeight: FontWeight.w600,

                  height: 1.4,

                ),

              ),

            ),

          ],

        ),

      ),

    );

  }

  // =========================================================

  // CHANGE STEP

  // =========================================================

  void goToStep(int step) {

    setState(() {

      currentStep = step;

    });

    if (_scrollController.hasClients) {

      _scrollController.animateTo(

        0,

        duration: const Duration(milliseconds: 350),

        curve: Curves.easeInOut,

      );

    }

  }

  // =========================================================

  // NEXT BUTTON

  // =========================================================

  void nextStep() {

    FocusScope.of(context).unfocus();

    if (currentStep == 0) {

      if (_academicFormKey.currentState!.validate()) {

        goToStep(1);

      }

      return;

    }

    if (currentStep == 1) {

      if (_careerFormKey.currentState!.validate()) {

        goToStep(2);

      }

      return;

    }

    if (currentStep == 2) {

      saveProfile();

    }

  }

  // =========================================================

  // BACK BUTTON

  // =========================================================

  void previousStep() {

    if (isSaving || isPickingCv) return;

    if (currentStep > 0) {

      goToStep(currentStep - 1);

    }

  }

  // Step 1 has no step before it, so its back arrow logs out and opens
  // Sign Up. It asks first, with the same dialog as Log Out in Profile.
  Future<void> _confirmLeaveSetup() async {
    if (!await confirmLogOut(context)) return;
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const SignupScreen()),
      (route) => false,
    );
  }

  // =========================================================

  // SELECT AND VALIDATE CV

  // =========================================================

  Future<void> pickCv() async {
    if (isPickingCv || isSaving) return;

    setState(() {
      isPickingCv = true;
    });

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (file == null) return;

      setState(() {
        isCheckingCv = true;
        cvError = null;
      });

      final result = await CvValidator.validate(
        fileName: file.name,
        sizeInBytes: await file.length(),
        readBytes: file.readAsBytes,
      );

      if (!mounted) return;

      setState(() {
        if (result.isValid) {
          selectedCvBytes = result.bytes;
          selectedCvName = file.name;
          selectedCvText = result.text;
          selectedCvSize = result.sizeInBytes;
          selectedCvPages = result.pageCount;
        } else {
          // Don't keep an invalid file
          _clearSelectedCv();
          cvError = result.error;
        }
      });

      if (result.isValid) {
        showMessage('Your CV has been selected successfully.');
      }
    } catch (e) {
      debugPrint('CV ERROR: $e');
      if (mounted) {
        setState(() {
          _clearSelectedCv();
          cvError = CvValidator.unreadableMessage;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          isPickingCv = false;
          isCheckingCv = false;
        });
      }
    }
  }

  void _clearSelectedCv() {
    selectedCvBytes = null;
    selectedCvName = null;
    selectedCvText = null;
    selectedCvSize = null;
    selectedCvPages = null;
  }

  // =========================================================

  // REMOVE SELECTED CV

  // =========================================================

  void removeCv() {

    if (isSaving) return;

    setState(() {

      _clearSelectedCv();

      cvError = null;

    });

  }

  // =========================================================

  // SAVE PROFILE

  // =========================================================

  Future<void> saveProfile() async {

    if (isSaving || isPickingCv) return;

    // ---------------------------------------------

    // CHECK REQUIRED INFORMATION

    // ---------------------------------------------

    if (selectedUniversity == null ||

        selectedMajor == null ||

        selectedDegree == null ||

        selectedGraduationStatus == null ||

        selectedCareerGoalId == null ||

        selectedExperienceLevel == null ||

        selectedGraduationDate == null) {

      showMessage(

        'Please complete all required profile fields.',

        isError: true,

      );

      return;

    }

    // ---------------------------------------------

    // CHECK CV

    // ---------------------------------------------

    if (selectedCvText == null ||

        selectedCvText!.trim().isEmpty ||

        selectedCvName == null) {

      setState(() => cvError = 'This field is required.');

      return;

    }

    // ---------------------------------------------

    // CHECK AUTHENTICATED USER

    // ---------------------------------------------

   final user = FirebaseAuth.instance.currentUser;

    if (user == null) {

      showMessage(

        'Your session has expired. Please log in again.',

        isError: true,

      );

      return;

    }

    final graduationYear = selectedGraduationDate!.year;

    final graduationMonth = selectedGraduationDate!.month;

    setState(() {

      isSaving = true;

    });

    try {

      // ---------------------------------------------

    // 1. SAVE EXTRACTED CV TEXT IN FIRESTORE

    // ---------------------------------------------

await UserService().saveCv(
        fileName: selectedCvName!,
        text: selectedCvText!,
      );

    // ---------------------------------------------

      // 2. SAVE ACADEMIC AND CAREER INFORMATION

      // ---------------------------------------------

      // saveProfile() has no graduationMonth parameter,
      // so it is saved with updateUser() first.

      await UserService().updateUser({
        'graduationMonth': graduationMonth,
      });

      await UserService().saveProfile(

        university: selectedUniversity!,

        degree: selectedDegree!,

        major: selectedMajor!,

        graduationStatus: selectedGraduationStatus!,

        graduationYear: graduationYear,

        careerGoalId: selectedCareerGoalId!,

        experienceLevel: selectedExperienceLevel!,

      );

      // saveProfile() sets profileCompleted = true

      // according to the team's UserService.

      if (!mounted) return;

      // ---------------------------------------------

      // 3. NAVIGATE TO HOME

      // ---------------------------------------------

      Navigator.pushAndRemoveUntil(

        context,

        MaterialPageRoute(

          builder: (context) => const HomeScreen(),

        ),

        (route) => false,

      );

    } on FirebaseException catch (e) {

      if (!mounted) return;

      if (e.code == 'unauthorized' ||

          e.code == 'permission-denied') {

        showMessage(

          'Could not save your profile. Please try again.',

          isError: true,

        );

      } else {

        showMessage(

          'Could not save your CV or profile. Please try again.',

          isError: true,

        );

      }

    } catch (_) {

      if (!mounted) return;

      showMessage(

        'Something went wrong while saving your profile. Please try again.',

        isError: true,

      );

    } finally {

      if (mounted) {

        setState(() {

          isSaving = false;

        });

      }

    }

  }

  // =========================================================

  // BUILD

  // =========================================================

  @override

  Widget build(BuildContext context) {

    return PopScope(

      // On steps 2 and 3 the phone's back button goes to the previous step,

      // like "Previous Step", instead of closing the app and losing what was

      // entered. On step 1 it works as before.

      canPop: currentStep == 0,

      onPopInvokedWithResult: (didPop, _) {

        if (!didPop) previousStep();

      },

      child: _buildPage(context),

    );

  }



  Widget _buildPage(BuildContext context) {

    return Scaffold(

      backgroundColor: AppColors.background,

      body: Stack(

        children: [

          // =================================================

          // TOP GRADIENT

          // =================================================

          Container(

            height: 315,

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

            ),

          ),

          // =================================================

          // ANIMATED BACKGROUND CIRCLES

          // =================================================

          SizedBox(

            height: 315,

            width: double.infinity,

            child: ClipRect(

              child: AnimatedBuilder(

                animation: _backgroundAnimation,

                builder: (context, child) {

                  final value =

                      _backgroundAnimation.value;

                  return Stack(

                    children: [

                      // LARGE LEFT RING

                      Positioned(

                        top: 35 + (value * 22),

                        left: -70 + (value * 14),

                        child: Container(

                          width: 175,

                          height: 175,

                          decoration: BoxDecoration(

                            shape: BoxShape.circle,

                            border: Border.all(

                              color: AppColors.lightTeal

                                  .withValues(

                                alpha: 0.12,

                              ),

                              width: 28,

                            ),

                          ),

                        ),

                      ),

                      // TOP RIGHT SOFT CIRCLE

                      Positioned(

                        top: -95 + (value * 18),

                        right: -60 - (value * 14),

                        child: Container(

                          width: 225,

                          height: 225,

                          decoration: BoxDecoration(

                            shape: BoxShape.circle,

                            color: AppColors.lightTeal

                                .withValues(

                              alpha: 0.10,

                            ),

                          ),

                        ),

                      ),

                      // BOTTOM RIGHT RING

                      Positioned(

                        top: 190 - (value * 20),

                        right: -80 + (value * 12),

                        child: Container(

                          width: 160,

                          height: 160,

                          decoration: BoxDecoration(

                            shape: BoxShape.circle,

                            border: Border.all(

                              color: AppColors.lightTeal

                                  .withValues(

                                alpha: 0.10,

                              ),

                              width: 22,

                            ),

                          ),

                        ),

                      ),

                      // SMALL FLOATING CIRCLE

                      Positioned(

                        top: 115 + (value * 18),

                        left: 135 - (value * 20),

                        child: Container(

                          width: 42,

                          height: 42,

                          decoration: BoxDecoration(

                            shape: BoxShape.circle,

                            color: AppColors.lightTeal

                                .withValues(

                              alpha: 0.07,

                            ),

                          ),

                        ),

                      ),

                    ],

                  );

                },

              ),

            ),

          ),

          // =================================================

          // PAGE CONTENT

          // =================================================

          SafeArea(

            child: SingleChildScrollView(

              controller: _scrollController,

              child: Column(

                children: [

                // =========================================

// TOP SECTION

// =========================================

SizedBox(

  height: 180,

  child: Padding(

    // The back button's 48 dp touch area is 3 wider than its 42 dp box on
    // each side, so the left padding and the space above are 3 less. The
    // box and the step number stay where they were.

    padding: const EdgeInsets.only(

      left: 19,

      right: 22,

    ),

    child: Column(

      children: [

        const SizedBox(height: 5),

        Row(

          children: [

            // BACK ARROW

            // The button draws the 42 dp box itself, so its touch area is
            // the full 48 dp around the box, not 40 dp inside it.

            IconButton(

              tooltip: 'Back',

              onPressed: currentStep > 0 ? previousStep : _confirmLeaveSetup,

              style: IconButton.styleFrom(

                fixedSize: const Size(42, 42),

                minimumSize: const Size(42, 42),

                backgroundColor: AppColors.onBrand.withValues(

                  alpha: 0.13,

                ),

                side: BorderSide(

                  color: AppColors.onBrand.withValues(

                    alpha: 0.18,

                  ),

                ),

                shape: RoundedRectangleBorder(

                  borderRadius: BorderRadius.circular(AppRadii.field),

                ),

                tapTargetSize: MaterialTapTargetSize.padded,

              ),

              icon: const Icon(

                Icons.arrow_back_rounded,

                color: AppColors.onBrand,

                size: 22,

              ),

            ),

            const Spacer(),

            // STEP NUMBER

            Container(

              padding: const EdgeInsets.symmetric(

                horizontal: 14,

                vertical: 9,

              ),

              decoration: BoxDecoration(

                color: AppColors.onBrand.withValues(

                  alpha: 0.13,

                ),

                borderRadius: BorderRadius.circular(AppRadii.card),

                border: Border.all(

                  color: AppColors.onBrand.withValues(

                    alpha: 0.18,

                  ),

                ),

              ),

              child: Text(

                'Step ${currentStep + 1} of 3',

                style: const TextStyle(

                  color: AppColors.onBrand,

                  fontSize: AppFontSize.caption,

                  fontWeight: FontWeight.w600,

                ),

              ),

            ),

          ],

        ),

      ],

    ),

  ),

),

                  // =========================================

                  // FORM SHEET

                  // =========================================

                  Container(

                    width: double.infinity,

                    constraints:

                        const BoxConstraints(

                      minHeight: 650,

                    ),

                    padding:

                        const EdgeInsets.fromLTRB(

                      24,

                      30,

                      24,

                      35,

                    ),

                    decoration:

                        BoxDecoration(

                      color:

                          AppColors.background,

                      borderRadius:

                          const BorderRadius.only(

                        topLeft:

                            Radius.circular(AppRadii.headerCurve),

                        topRight:

                            Radius.circular(AppRadii.headerCurve),

                      ),

                    ),

                    child: Column(

                      crossAxisAlignment:

                          CrossAxisAlignment.start,

                      children: [

                        // TEAL ACCENT

                        Container(

                          width: 42,

                          height: 5,

                          decoration:

                              BoxDecoration(

                            color: AppColors.teal,

                            borderRadius:

                                BorderRadius.circular(

                              AppRadii.card,

                            ),

                          ),

                        ),

                        const SizedBox(height: 19),

                        // =================================

                        // TITLE

                        // =================================

                        Text(

                          getStepTitle(),

                          style: TextStyle(

                            color: AppColors.navyText,

                            fontSize: AppFontSize.pageTitle,

                            fontWeight:

                                FontWeight.w800,

                            letterSpacing: -0.7,

                          ),

                        ),

                        const SizedBox(height: 8),

                        Text(

                          getStepSubtitle(),

                          style: TextStyle(

                            color: AppColors

                                .secondaryText,

                            fontSize: AppFontSize.bodyLarge,

                            height: 1.5,

                          ),

                        ),

                        const SizedBox(height: 25),

                        // =================================

                        // PROGRESS INDICATOR

                        // =================================

                        buildProgressIndicator(),

                        const SizedBox(height: 32),

                        // =================================

                        // CURRENT STEP CONTENT

                        // =================================

                        AnimatedSwitcher(

                          duration: const Duration(

                            milliseconds: 280,

                          ),

                          child: KeyedSubtree(

                            key: ValueKey(currentStep),

                            // Field errors ("This field is required.") use
                            // AppColors.errorText, the red of the CV error
                            // on step 3, so every error on Setup has one
                            // colour in light and dark mode.

                            child: Theme(

                              data: Theme.of(context).copyWith(

                                colorScheme: Theme.of(context)
                                    .colorScheme
                                    .copyWith(error: AppColors.errorText),

                              ),

                              child: buildCurrentStep(),

                            ),

                          ),

                        ),

                        const SizedBox(height: 32),

                        // =================================

                        // CONTINUE / SAVE BUTTON

                        // =================================

                        buildMainButton(),

                        const SizedBox(height: 17),

                        // =================================

                        // PREVIOUS BUTTON

                        // =================================

                        if (currentStep > 0)

                          Center(

                            child: TextButton(

                              onPressed: isSaving

                                  ? null

                                  : previousStep,

                              child: Text(

                                'Previous Step',

                                style: TextStyle(

                                  color: AppColors

                                      .secondaryText,

                                  fontSize: AppButtonMetrics.textLabelSize,

                                  fontWeight:

                                      FontWeight.w600,

                                ),

                              ),

                            ),

                          ),

                      ],

                    ),

                  ),

                ],

              ),

            ),

          ),

        ],

      ),

    );

  }

  // =========================================================

  // STEP TITLES

  // =========================================================

  String getStepTitle() {

    switch (currentStep) {

      case 0:

        return 'Academic Information';

      case 1:

        return 'Career Information';

      case 2:

        return 'Upload Your CV';

      default:

        return 'Complete Your Profile';

    }

  }

  String getStepSubtitle() {

    switch (currentStep) {

      case 0:

        return "Let's start with your educational background.";

      case 1:

        return 'Help Masra understand your career goals and experience.';

      case 2:

        return 'One last step! Upload your CV to complete your profile.';

      default:

        return '';

    }

  }

  // =========================================================

  // PROGRESS INDICATOR

  // =========================================================

  Widget buildProgressIndicator() {

    return Row(

      children: List.generate(3, (index) {

        final isCompleted =

            index < currentStep;

        final isCurrent =

            index == currentStep;

        return Expanded(

          child: Row(

            children: [

              AnimatedContainer(

                duration: const Duration(

                  milliseconds: 250,

                ),

                width: 31,

                height: 31,

                decoration: BoxDecoration(

                  color: isCompleted

                      ? AppColors.teal

                      : isCurrent

                          ? AppColors.navy

                          : AppColors.lightGray,

                  shape: BoxShape.circle,

                ),

                child: Center(

                  child: isCompleted

                      ? const Icon(

                          Icons.check_rounded,

                          color: AppColors.onBrand,

                          size: 18,

                        )

                      : Text(

                          '${index + 1}',

                          style: TextStyle(

                            color: isCurrent

                                ? AppColors.onBrand

                                : AppColors

                                    .secondaryText,

                            fontSize: AppFontSize.body,

                            fontWeight:

                                FontWeight.w700,

                          ),

                        ),

                ),

              ),

              if (index < 2)

                Expanded(

                  child: Container(

                    height: 3,

                    margin:

                        const EdgeInsets.symmetric(

                      horizontal: 7,

                    ),

                    decoration: BoxDecoration(

                      color: index < currentStep

                          ? AppColors.teal

                          : AppColors.lightGray,

                      borderRadius:

                          BorderRadius.circular(

                        AppRadii.small,

                      ),

                    ),

                  ),

                ),

            ],

          ),

        );

      }),

    );

  }

  // =========================================================

  // CURRENT STEP

  // =========================================================

  Widget buildCurrentStep() {

    switch (currentStep) {

      case 0:

        return buildAcademicStep();

      case 1:

        return buildCareerStep();

      case 2:

        return buildCvStep();

      default:

        return const SizedBox.shrink();

    }

  }

  // =========================================================

  // STEP 1: ACADEMIC INFORMATION

  // =========================================================

  Widget buildAcademicStep() {

    return Form(

      key: _academicFormKey,

      child: Column(

        crossAxisAlignment:

            CrossAxisAlignment.start,

        children: [

          // UNIVERSITY

          buildDropdown(

            label: 'University',

            hint: 'Select your university',

            icon: Icons.account_balance_outlined,

            value: selectedUniversity,

            items: ProfileOptions.universities

                .map(

                  (university) => DropdownMenuItem<String>(

                    value: university,

                    child: Text(

                      university,

                      overflow: TextOverflow.ellipsis,

                    ),

                  ),

                )

                .toList(),

            onChanged: (value) {

              setState(() {

                selectedUniversity = value;

              });

            },

          ),

          const SizedBox(height: 20),

          // DEGREE

          buildDropdown(

            label: 'Degree',

            hint: 'Select your degree',

            icon: Icons.school_outlined,

            value: selectedDegree,

            items: ProfileOptions.degrees

                .map(

                  (degree) =>

                      DropdownMenuItem(

                    value: degree,

                    child: Text(degree),

                  ),

                )

                .toList(),

            onChanged: (value) {

              setState(() {

                selectedDegree = value;

              });

            },

          ),

          const SizedBox(height: 20),

          // MAJOR

          buildDropdown(

            label: 'Major',

            hint: 'Select your major',

            icon: Icons.menu_book_outlined,

            value: selectedMajor,

            items: ProfileOptions.majors

                .map(

                  (major) => DropdownMenuItem<String>(

                    value: major,

                    child: Text(

                      major,

                      overflow: TextOverflow.ellipsis,

                    ),

                  ),

                )

                .toList(),

            onChanged: (value) {

              setState(() {

                selectedMajor = value;

              });

            },

          ),

        ],

      ),

    );

  }

  // =========================================================

  // STEP 2: CAREER INFORMATION

  // =========================================================

  Widget buildCareerStep() {

    return Form(

      key: _careerFormKey,

      child: Column(

        crossAxisAlignment:

            CrossAxisAlignment.start,

        children: [

          // GRADUATION STATUS

          buildDropdown(

            label: 'Academic Status',

            hint: 'Select your status',

            icon: Icons

                .workspace_premium_outlined,

            value:

                selectedGraduationStatus,

            items: ProfileOptions.graduationStatuses

                .map(

                  (status) =>

                      DropdownMenuItem(

                    value: status,

                    child: Text(status),

                  ),

                )

                .toList(),

            onChanged: (value) {

              setState(() {

                selectedGraduationStatus =

                    value;

                // Clear the date if it's outside the new status range

                final range = graduationDateRange(value);

                final date = selectedGraduationDate;

                if (date != null &&
                    range != null &&
                    !isDateInRange(date, range)) {

                  selectedGraduationDate = null;

                }

              });

            },

          ),

          const SizedBox(height: 20),

          // GRADUATION DATE (MONTH + YEAR)

          buildGraduationDateField(),

          const SizedBox(height: 20),

          // CAREER GOAL

          buildDropdown(

            label: 'Career Goal',

            hint: 'Select your career goal',

            icon: Icons.flag_outlined,

            value: selectedCareerGoalId,

            items: ProfileOptions.careerGoals.entries

                .map(

                  (entry) =>

                      DropdownMenuItem(

                    value: entry.key,

                    child: Text(

                      entry.value,

                      overflow:

                          TextOverflow.ellipsis,

                    ),

                  ),

                )

                .toList(),

            onChanged: (value) {

              setState(() {

                selectedCareerGoalId =

                    value;

              });

            },

          ),

          const SizedBox(height: 20),

          // EXPERIENCE LEVEL

          buildDropdown(

            label: 'Current Experience Level',

            hint: 'Select your experience level',

            icon: Icons

                .trending_up_rounded,

            value:

                selectedExperienceLevel,

            items: ProfileOptions.experienceLevels

                .map(

                  (level) =>

                      DropdownMenuItem(

                    value: level,

                    child: Text(level),

                  ),

                )

                .toList(),

            onChanged: (value) {

              setState(() {

                selectedExperienceLevel =

                    value;

              });

            },

          ),

        ],

      ),

    );

  }

  // =========================================================

  // STEP 3: CV UPLOAD

  // =========================================================

  Widget buildCvStep() {

    final hasCv =

        selectedCvText != null &&

        selectedCvName != null;

    return Column(

      crossAxisAlignment:

          CrossAxisAlignment.start,

      children: [

        // =========================================

        // UPLOAD CARD

        // =========================================

        Container(

          width: double.infinity,

          padding:

              const EdgeInsets.symmetric(

            horizontal: 20,

            vertical: 30,

          ),

          decoration: BoxDecoration(

            color: AppColors

                .softBackground,

            borderRadius:

                BorderRadius.circular(

              AppRadii.card,

            ),

            border: Border.all(

              color: cvError != null

                  ? AppColors.errorText

                  : hasCv

                      ? AppColors.tealText

                      : AppColors.lightGray,

              width: 1.5,

            ),

          ),

          child: Column(

            children: [

              // ICON

              Container(

                width: 70,

                height: 70,

                decoration: BoxDecoration(

                  color: hasCv

                      ? AppColors.lightTeal

                      : AppColors.lightTeal

                          .withValues(

                        alpha: 0.65,

                      ),

                  borderRadius:

                      BorderRadius.circular(

                    AppRadii.card,

                  ),

                ),

                child: isCheckingCv

                    ? Center(

                        child: SizedBox(

                          width: 28,

                          height: 28,

                          child: CircularProgressIndicator(

                            strokeWidth: 2.5,

                            color: AppColors.tealText,

                          ),

                        ),

                      )

                    : Icon(

                        hasCv

                            ? Icons

                                .description_rounded

                            : Icons

                                .upload_file_rounded,

                        color: AppColors.tealText,

                        size: 33,

                      ),

              ),

              const SizedBox(height: 20),

              // TITLE

              Text(

                isCheckingCv

                    ? 'Checking Your CV...'

                    : hasCv

                        ? 'CV Selected'

                        : 'Upload Your CV',

                style: TextStyle(

                  color: AppColors.navyText,

                  fontSize: 18,

                  fontWeight:

                      FontWeight.w800,

                ),

              ),

              const SizedBox(height: 8),

              // DESCRIPTION

              Text(

                hasCv

                    ? selectedCvName!

                    : 'Choose your CV to complete your profile.',

                textAlign:

                    TextAlign.center,

                style: TextStyle(

                  color: AppColors

                      .secondaryText,

                  fontSize: AppFontSize.body,

                  height: 1.5,

                ),

              ),

              // FILE DETAILS (success state)

              if (hasCv && selectedCvSize != null && selectedCvPages != null) ...[

                const SizedBox(height: 8),

                Row(

                  mainAxisAlignment: MainAxisAlignment.center,

                  children: [

                    Icon(

                      Icons.check_circle_rounded,

                      color: AppColors.tealText,

                      size: 16,

                    ),

                    const SizedBox(width: 6),

                    Text(

                      '${CvValidator.formatSize(selectedCvSize!)} · '

                      '$selectedCvPages ${selectedCvPages == 1 ? 'page' : 'pages'}',

                      style: TextStyle(

                        color: AppColors.tealText,

                        fontSize: AppFontSize.caption,

                        fontWeight: FontWeight.w700,

                      ),

                    ),

                  ],

                ),

              ],

              const SizedBox(height: 8),

              Text(

                'PDF only · Max 5 MB · Up to 3 pages',

                style: TextStyle(

                  color: AppColors.tealText,

                  fontSize: AppFontSize.caption,

                  fontWeight:

                      FontWeight.w600,

                ),

              ),

              // VALIDATION ERROR

              if (cvError != null) ...[

                const SizedBox(height: 14),

                // Screen readers read the message as soon as it appears
                Semantics(

                  liveRegion: true,

                  container: true,

                  child: Row(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Icon(

                        Icons.error_outline_rounded,

                        color: AppColors.errorText,

                        size: 18,

                      ),

                      const SizedBox(width: 7),

                      Expanded(

                        child: Text(

                          cvError!,

                          style: TextStyle(

                            color: AppColors.errorText,

                            fontSize: AppFontSize.caption,

                            fontWeight: FontWeight.w600,

                            height: 1.4,

                          ),

                        ),

                      ),

                    ],

                  ),

                ),

              ],

              const SizedBox(height: 24),

              // SELECT FILE BUTTON

              SizedBox(

                width: double.infinity,

                height: 50,

                child: OutlinedButton.icon(

                  onPressed:

                      isPickingCv || isSaving

                          ? null

                          : pickCv,

                  style:

                      OutlinedButton.styleFrom(

                    foregroundColor:

                        AppColors.navyText,

                    side: BorderSide(

                      color: AppColors.tealText,

                      width: 1.3,

                    ),

                    shape:

                        RoundedRectangleBorder(

                      borderRadius:

                          BorderRadius.circular(

                        AppRadii.medium,

                      ),

                    ),

                  ),

                  icon: isPickingCv

                      ? SizedBox(

                          width: 17,

                          height: 17,

                          child:

                              CircularProgressIndicator(

                            strokeWidth: 2,

                            color:

                                AppColors.tealText,

                          ),

                        )

                      : Icon(

                          hasCv

                              ? Icons

                                  .refresh_rounded

                              : Icons

                                  .upload_rounded,

                          size: 21,

                        ),

                  label: Text(

                    isPickingCv

                        ? 'Checking File...'

                        : hasCv

                            ? 'Change CV'

                            : 'Choose PDF File',

                    style: const TextStyle(

                      fontSize: AppFontSize.bodyLarge,

                      fontWeight:

                          FontWeight.w700,

                    ),

                  ),

                ),

              ),

              // REMOVE BUTTON

              if (hasCv) ...[

                const SizedBox(

                  height: 12,

                ),

                TextButton.icon(

                  onPressed: isSaving

                      ? null

                      : removeCv,

                  icon: const Icon(

                    Icons

                        .delete_outline_rounded,

                    size: 18,

                  ),

                  label: const Text(

                    'Remove File',

                  ),

                  style:

                      TextButton.styleFrom(

                    // The red of the errors on Setup

                    foregroundColor:

                        AppColors.errorText,

                  ),

                ),

              ],

            ],

          ),

        ),

        const SizedBox(height: 22),

        // =========================================

        // INFORMATION CARD

        // =========================================

        Container(

          width: double.infinity,

          padding:

              const EdgeInsets.all(17),

          decoration: BoxDecoration(

            color: AppColors.lightTeal

                .withValues(

              alpha: 0.45,

            ),

            borderRadius:

                BorderRadius.circular(

              AppRadii.row,

            ),

          ),

          child: Row(

            crossAxisAlignment:

                CrossAxisAlignment.start,

            children: [

              Icon(

                Icons

                    .info_outline_rounded,

                color: AppColors.tealText,

                size: 21,

              ),

              const SizedBox(width: 12),

              Expanded(

                child: Text(

                  'Your CV helps Masra understand your skills, experience, and qualifications to provide personalized recommendations.',

                  style: TextStyle(

                    color: AppColors

                        .secondaryNavy,

                    fontSize: AppFontSize.caption,

                    height: 1.55,

                  ),

                ),

              ),

            ],

          ),

        ),

      ],

    );

  }

  // =========================================================

  // GRADUATION DATE HELPERS

  // =========================================================

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  DateTime get _currentMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  // Allowed range for the given status (null if no status selected yet)
  // Student: current month -> 6 years ahead
  // Graduate: January 2000 -> current month
  DateTimeRange? graduationDateRange(String? status) {
    if (status == null) return null;

    final current = _currentMonth;

    if (status == 'Student') {
      return DateTimeRange(
        start: current,
        end: DateTime(current.year + 6, current.month),
      );
    }

    return DateTimeRange(
      start: DateTime(2000, 1),
      end: current,
    );
  }

  bool isDateInRange(DateTime date, DateTimeRange range) {
    return !date.isBefore(range.start) && !date.isAfter(range.end);
  }

  // e.g. "June 2027"
  String formatGraduationDate(DateTime date) {
    return '${_monthNames[date.month - 1]} ${date.year}';
  }

  // =========================================================

  // GRADUATION DATE PICKER (BOTTOM SHEET)

  // =========================================================

  Future<void> pickGraduationDate(FormFieldState<DateTime> field) async {
    final range = graduationDateRange(selectedGraduationStatus);

    if (range == null) {
      showMessage(
        'Please select your academic status first.',
        isError: true,
      );
      return;
    }

    FocusScope.of(context).unfocus();

    final current = selectedGraduationDate;

    // Value shown in the sheet; only applied when Done is pressed
    var tempDate = current != null && isDateInRange(current, range)
        ? current
        : _currentMonth;

    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.large),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: SizedBox(
            height: 300,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: AppButtonMetrics.pickerLabelSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(sheetContext, tempDate),
                        child: Text(
                          'Done',
                          style: TextStyle(
                            color: AppColors.tealText,
                            fontSize: AppButtonMetrics.pickerLabelSize,
                            fontWeight: AppButtonMetrics.labelWeight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: AppColors.lightGray,
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.monthYear,
                    initialDateTime: tempDate,
                    minimumDate: range.start,
                    maximumDate: range.end,
                    minimumYear: range.start.year,
                    maximumYear: range.end.year,
                    onDateTimeChanged: (date) {
                      tempDate = DateTime(date.year, date.month);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedGraduationDate = picked;
    });

    field.didChange(picked);

    // Clear the "required" error if it was showing
    if (field.hasError) field.validate();
  }

  // =========================================================

  // GRADUATION DATE FIELD

  // =========================================================

  Widget buildGraduationDateField() {
    final date = selectedGraduationDate;

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.field),
      borderSide: BorderSide(
        color: AppColors.lightGray,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Graduation Date',
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.bodyLarge,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 9),
        FormField<DateTime>(
          validator: (_) {
            if (selectedGraduationDate == null) {
              return 'This field is required.';
            }
            return null;
          },
          builder: (field) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => pickGraduationDate(field),
              child: InputDecorator(
                isEmpty: date == null,
                decoration: InputDecoration(
                  hintText: 'Select your graduation month and year',
                  hintStyle: TextStyle(
                    color: AppColors.hintText,
                    fontSize: AppFontSize.body,
                  ),
                  errorText: field.errorText,
                  prefixIcon: Icon(
                    Icons.calendar_month_outlined,
                    color: AppColors.secondaryText,
                    size: 21,
                  ),
                  suffixIcon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppColors.secondaryText,
                  ),
                  filled: true,
                  fillColor: AppColors.softBackground,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 18,
                  ),
                  border: border,
                  enabledBorder: border,
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadii.field),
                    borderSide: BorderSide(
                      color: AppColors.tealText,
                      width: 1.5,
                    ),
                  ),
                ),
                child: Text(
                  date == null ? '' : formatGraduationDate(date),
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.bodyLarge,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // =========================================================

  // TEXT FIELD

  // =========================================================

  Widget buildTextField({

    required TextEditingController controller,

    required String label,

    required String hint,

    required IconData icon,

    TextInputType keyboardType =

        TextInputType.text,

    String? Function(String?)? validator,

  }) {

    return Column(

      crossAxisAlignment:

          CrossAxisAlignment.start,

      children: [

        Text(

          label,

          style: TextStyle(

            color: AppColors.navyText,

            fontSize: AppFontSize.bodyLarge,

            fontWeight:

                FontWeight.w700,

          ),

        ),

        const SizedBox(height: 9),

        TextFormField(

          controller: controller,

          keyboardType: keyboardType,

          validator: validator,

          style: TextStyle(

            color: AppColors.navyText,

            fontSize: AppFontSize.bodyLarge,

          ),

          decoration: InputDecoration(

            hintText: hint,

            hintStyle:

                TextStyle(

              color: AppColors

                  .hintText,

              fontSize: AppFontSize.body,

            ),

            prefixIcon: Icon(

              icon,

              color: AppColors

                  .secondaryText,

              size: 21,

            ),

            filled: true,

            fillColor: AppColors

                .softBackground,

            contentPadding:

                const EdgeInsets.symmetric(

              horizontal: 17,

              vertical: 18,

            ),

            border:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors

                    .lightGray,

              ),

            ),

            enabledBorder:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors

                    .lightGray,

              ),

            ),

            focusedBorder:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors.tealText,

                width: 1.5,

              ),

            ),

            errorBorder:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors.errorText,

              ),

            ),

          ),

        ),

      ],

    );

  }

  // =========================================================

  // DROPDOWN FIELD

  // =========================================================

  Widget buildDropdown({

    required String label,

    required String hint,

    required IconData icon,

    required String? value,

    required List<DropdownMenuItem<String>>

        items,

    required ValueChanged<String?>

        onChanged,

  }) {

    return Column(

      crossAxisAlignment:

          CrossAxisAlignment.start,

      children: [

        Text(

          label,

          style: TextStyle(

            color: AppColors.navyText,

            fontSize: AppFontSize.bodyLarge,

            fontWeight:

                FontWeight.w700,

          ),

        ),

        const SizedBox(height: 9),

        DropdownButtonFormField<String>(
          // Clears "This field is required." as soon as a value is chosen
          autovalidateMode: AutovalidateMode.onUserInteraction,

          initialValue: value,

          isExpanded: true,

          // The dropdown draws its hint itself and ignores the decoration's
          // hintStyle, so the hint's colour and size are set here.
          hint: Text(
            hint,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.hintText, fontSize: AppFontSize.body),
          ),

          items: items,

          onChanged: onChanged,

          validator: (value) {

            if (value == null ||

                value.isEmpty) {

              return 'This field is required.';

            }

            return null;

          },

          style: TextStyle(

            color: AppColors.navyText,

            fontSize: AppFontSize.bodyLarge,

          ),

          dropdownColor:

              AppColors.softBackground,

          icon: Icon(

            Icons

                .keyboard_arrow_down_rounded,

            color: AppColors

                .secondaryText,

          ),

          decoration: InputDecoration(

            hintText: hint,

            prefixIcon: Icon(

              icon,

              color: AppColors

                  .secondaryText,

              size: 21,

            ),

            filled: true,

            fillColor: AppColors

                .softBackground,

            contentPadding:

                const EdgeInsets.symmetric(

              horizontal: 17,

              vertical: 18,

            ),

            border:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors

                    .lightGray,

              ),

            ),

            enabledBorder:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors

                    .lightGray,

              ),

            ),

            focusedBorder:

                OutlineInputBorder(

              borderRadius:

                  BorderRadius.circular(

                AppRadii.field,

              ),

              borderSide:

                  BorderSide(

                color: AppColors.tealText,

                width: 1.5,

              ),

            ),

          ),

        ),

      ],

    );

  }

  // =========================================================

  // MAIN BUTTON

  // =========================================================

  Widget buildMainButton() {

    final isLastStep =

        currentStep == 2;

// The button stays enabled on an incomplete step: tapping it shows
    // "This field is required." under every field that is still empty.
    final isDisabled = isSaving || isPickingCv;

    return Container(

      width: double.infinity,

      height: AppButtonMetrics.primaryHeight,

      decoration: BoxDecoration(

        borderRadius:

            BorderRadius.circular(

          AppButtonMetrics.primaryRadius,

        ),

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

        onPressed:

            isDisabled

                ? null

                : nextStep,

        style:

            ElevatedButton.styleFrom(

          backgroundColor:

              Colors.transparent,

          disabledBackgroundColor:

              Colors.transparent,

          shadowColor:

              Colors.transparent,

          foregroundColor:

              AppColors.onBrand,

          disabledForegroundColor:

              AppColors.onBrand,

          shape:

              RoundedRectangleBorder(

            borderRadius:

                BorderRadius.circular(

              AppButtonMetrics.primaryRadius,

            ),

          ),

        ),

        child: isSaving

            ? const SizedBox(

                width: 23,

                height: 23,

                child:

                    CircularProgressIndicator(

                  color:

                      AppColors.onBrand,

                  strokeWidth: 2.5,

                ),

              )

            : Row(

                mainAxisAlignment:

                    MainAxisAlignment.center,

                children: [

                  Text(

                    isLastStep

                        ? 'Save & Finish'

                        : 'Continue',

                    style:

                        const TextStyle(

                      fontSize: AppButtonMetrics.primaryLabelSize,

                      fontWeight:

                          AppButtonMetrics.labelWeight,

                    ),

                  ),

                  const SizedBox(

                    width: 10,

                  ),

                  Icon(

                    isLastStep

                        ? Icons

                            .check_rounded

                        : Icons

                            .arrow_forward_rounded,

                    size: 22,

                  ),

                ],

              ),

      ),

    );

  }

}
