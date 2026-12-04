import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_button_metrics.dart';
import '../theme/app_radii.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';
import 'login_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:masra/services/user_service.dart';
import 'package:masra/services/welcome_email_service.dart';
import 'profile_setup_screen.dart';
import '../utils/validators.dart';
import '../widgets/password_rules_checklist.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen>
    with SingleTickerProviderStateMixin {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _confirmFocus = FocusNode();

  bool hidePassword = true;
  bool hideConfirmPassword = true;
  bool _loading = false;

  // A field shows its message only after the user left it, or after Create
  // Account was tapped. The password checklist shows as soon as typing starts.
  bool _nameTouched = false;
  bool _emailTouched = false;
  bool _passwordTouched = false;
  bool _confirmTouched = false;

  // True after Create Account was tapped once. From then on every field
  // shows what is wrong with it now, and the message goes away as soon as
  // the field is fixed.
  bool _submitted = false;

  final _scrollController = ScrollController();

  static const Color _successColor = PasswordRulesChecklist.successColor;

  late AnimationController _backgroundController;
  late Animation<double> _backgroundAnimation;

  @override
  void initState() {
    super.initState();

    // Re-validate live on every keystroke
    nameController.addListener(_onFieldChanged);
    emailController.addListener(_onFieldChanged);
    passwordController.addListener(_onFieldChanged);
    confirmPasswordController.addListener(_onFieldChanged);

    // Leaving a field counts as touching it
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) setState(() => _nameTouched = true);
    });
    _emailFocus.addListener(() {
      if (!_emailFocus.hasFocus) setState(() => _emailTouched = true);
    });
    _confirmFocus.addListener(() {
      if (!_confirmFocus.hasFocus) setState(() => _confirmTouched = true);
    });

    _backgroundController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat(reverse: true);






    _backgroundAnimation = CurvedAnimation(
      parent: _backgroundController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _backgroundController.dispose();
    _scrollController.dispose();

    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();

    _nameFocus.dispose();
    _emailFocus.dispose();
    _confirmFocus.dispose();

    super.dispose();
  }

  void _onFieldChanged() {
    setState(() {
      if (passwordController.text.isNotEmpty) _passwordTouched = true;
    });
  }

  // ===============================================================
  // VALIDATION RULES (shared, see utils/validators.dart)
  // ===============================================================
  String? _nameError(String? value) => Validators.fullName(value);

  String? _emailError(String? value) => Validators.email(value);

  String? _confirmError(String? value) =>
      Validators.confirmPassword(value, passwordController.text);

  // The checklist under the field lists the rules, so the field itself only
  // says what is wrong in one short line.
  String? _passwordError(String? value) {
    if (value == null || value.isEmpty) return 'Password is required.';
    if (PasswordValidator.validate(value) != null) {
      return 'Your password must meet all the rules below.';
    }
    return null;
  }

Future<void> createAccount() async {
  if (_loading) return; // a second tap in the same frame
  // Show the message under every empty or invalid field, even untouched
  // ones. The fields are checked here, not by the Form, so a message
  // never stays after its field is fixed. A new field must be added here.
  setState(() => _submitted = true);
  final errors = [
    _nameError(nameController.text),
    _emailError(emailController.text),
    _passwordError(passwordController.text),
    _confirmError(confirmPasswordController.text),
  ];
  if (errors.any((error) => error != null)) return;

  setState(() => _loading = true);

  final name = nameController.text.trim();
  final email = emailController.text.trim();

  try {
    // 1) إنشاء الحساب في Authentication
    await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: passwordController.text,
    );

    // 2) إنشاء وثيقة اليوزر في Firestore
    try {
      await UserService().createUser(fullName: name, email: email);
    } catch (_) {
      // لو فشلت الوثيقة، نحذف الحساب عشان يقدر يسجل من جديد
      try {
        await FirebaseAuth.instance.currentUser?.delete();
      } catch (_) {}
      _showMessage('Something went wrong. Please try again.', isError: true);
      return;
    }

    // 3) إيميل الترحيب: يرسل في الخلفية وما يوقف التسجيل لو فشل
    WelcomeEmailService().send(fullName: name);

    _showMessage('Account created successfully!', subtitle: 'Welcome to Masra.');

    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const ProfileSetupScreen()),
      (route) => false,
    );
  } on FirebaseAuthException catch (e) {
    final message = switch (e.code) {
      'email-already-in-use' => 'An account with this email already exists.',
      'network-request-failed' => 'No internet connection. Please try again.',
      _ => 'Something went wrong. Please try again.',
    };
    _showMessage(message, isError: true);
  } finally {
    if (mounted) setState(() => _loading = false);
  }
}

void _showMessage(String title, {String? subtitle, bool isError = false}) {
  if (!mounted) return;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.softBackground,
      elevation: 8,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 22),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.row)),
      duration: Duration(seconds: isError ? 3 : 1),
      content: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isError ? const Color(0xFFFDECEC) : const Color(0xFFE4F6EF),
              borderRadius: BorderRadius.circular(AppRadii.small),
            ),
            child: Icon(
              isError ? Icons.error_outline_rounded : Icons.check_rounded,
              color: isError ? const Color(0xFFD64545) : const Color(0xFF23966F),
              size: 22,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.navyText,
                    fontSize: AppFontSize.bodyLarge,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(color: AppColors.secondaryText, fontSize: AppFontSize.caption),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 5),
          IconButton(
            tooltip: 'Close',
            onPressed: () => ScaffoldMessenger.of(context).hideCurrentSnackBar(),
            icon: Icon(Icons.close_rounded, color: AppColors.secondaryText, size: 19),
          ),
        ],
      ),
    ),
  );
}


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // =====================================================
          // TOP GRADIENT BACKGROUND
          // =====================================================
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

          // =====================================================
          // ANIMATED BACKGROUND CIRCLES
          // =====================================================
          SizedBox(
            height: 315,
            width: double.infinity,
            child: ClipRect(
              child: AnimatedBuilder(
                animation: _backgroundAnimation,
                builder: (context, child) {
                  final value = _backgroundAnimation.value;

                  return Stack(
                    children: [
                      // ---------------------------------------------
                      // LARGE LEFT RING
                      // ---------------------------------------------
                      Positioned(
                        top: 35 + (value * 22),
                        left: -70 + (value * 14),
                        child: Container(
                          width: 175,
                          height: 175,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.lightTeal.withValues(
                                alpha: 0.12,
                              ),
                              width: 28,
                            ),
                          ),
                        ),
                      ),

                      // ---------------------------------------------
                      // TOP RIGHT SOFT CIRCLE
                      // ---------------------------------------------
                      Positioned(
                        top: -95 + (value * 18),
                        right: -60 - (value * 14),
                        child: Container(
                          width: 225,
                          height: 225,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.lightTeal.withValues(
                              alpha: 0.10,
                            ),
                          ),
                        ),
                      ),

                      // ---------------------------------------------
                      // BOTTOM RIGHT RING
                      // ---------------------------------------------
                      Positioned(
                        top: 190 - (value * 20),
                        right: -80 + (value * 12),
                        child: Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.lightTeal.withValues(
                                alpha: 0.10,
                              ),
                              width: 22,
                            ),
                          ),
                        ),
                      ),

                      // ---------------------------------------------
                      // SMALL FLOATING CIRCLE
                      // ---------------------------------------------
                      Positioned(
                        top: 115 + (value * 18),
                        left: 135 - (value * 20),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.lightTeal.withValues(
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

          // =====================================================
          // PAGE CONTENT
          // =====================================================
          SafeArea(
            child: SingleChildScrollView(
              controller: _scrollController,
              child: Column(
                children: [
                  // =================================================
                  // TOP SECTION
                  // =================================================
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 22),
                    child: Column(
                      children: [
                        
                        SizedBox(height: 42),

                        // ---------------------------------------------
                        // SUBTITLE
                        // ---------------------------------------------
                        /*const Text(
                          'Your journey starts here.',
                          style: TextStyle(
                            color: AppColors.white,
                            fontSize: AppFontSize.label,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
*/
                        SizedBox(height: 28),
                      ],
                    ),
                  ),

                  // =================================================
                  // FORM SHEET
                  // =================================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      26,
                      24,
                      20,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(AppRadii.headerCurve),
                        topRight: Radius.circular(AppRadii.headerCurve),
                      ),
                    ),
                    child: Form(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ---------------------------------------------
                          // SMALL TEAL ACCENT
                          // ---------------------------------------------
                          Container(
                            width: 42,
                            height: 5,
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              borderRadius: BorderRadius.circular(AppRadii.card),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // ---------------------------------------------
                          // TITLE
                          // ---------------------------------------------
                          Text(
                            'Create Your Account',
                            style: TextStyle(
                              color: AppColors.navyText,
                              fontSize: AppFontSize.pageTitle,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                            ),
                          ),

                          const SizedBox(height: 7),

                          Text(
                            'Join Masra and start building a career path made for you.',
                            style: TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: AppFontSize.bodyLarge,
                              height: 1.45,
                            ),
                          ),

                          const SizedBox(height: 22),

                          // =================================================
                          // FULL NAME
                          // =================================================
                          _buildField(
                            controller: nameController,
                            label: 'Name',
                            hint: 'Enter your name',
                            icon: Icons.person_outline_rounded,
                            focusNode: _nameFocus,
                            errorText: _nameTouched || _submitted
                                ? _nameError(nameController.text)
                                : null,
                          ),

                          const SizedBox(height: 14),

                          // =================================================
                          // EMAIL
                          // =================================================
                          _buildField(
                            controller: emailController,
                            label: 'Email Address',
                            hint: Validators.emailHint,
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            focusNode: _emailFocus,
                            errorText: _emailTouched || _submitted
                                ? _emailError(emailController.text)
                                : null,
                            // Green check once the email is valid
                            suffixIcon: _emailError(emailController.text) ==
                                    null
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: _successColor,
                                    size: 21,
                                  )
                                : null,
                          ),

                          const SizedBox(height: 14),

                          // =================================================
                          // PASSWORD
                          // =================================================
                          _buildField(
                            controller: passwordController,
                            label: 'Password',
                            hint: 'Create a password',
                            icon: Icons.lock_outline_rounded,
                            obscureText: hidePassword,
                            suffixIcon: IconButton(
                              tooltip: 'Show or hide password',
                              onPressed: () {
                                setState(() {
                                  hidePassword = !hidePassword;
                                });
                              },
                              icon: Icon(
                                hidePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: AppColors.secondaryText,
                                size: 21,
                              ),
                            ),
                            // Before the first Create Account tap the
                            // rules checklist is the only feedback.
                            errorText: _submitted
                                ? _passwordError(passwordController.text)
                                : null,
                          ),

                          // Live rules checklist, shown once typing starts
                          if (_passwordTouched) ...[
                            const SizedBox(height: 10),
                            PasswordRulesChecklist(
                              password: passwordController.text,
                            ),
                          ],

                          const SizedBox(height: 14),

                          // =================================================
                          // CONFIRM PASSWORD
                          // =================================================
                          _buildField(
                            controller: confirmPasswordController,
                            label: 'Confirm Password',
                            hint: 'Re-enter your password',
                            icon: Icons.verified_user_outlined,
                            obscureText: hideConfirmPassword,
                            focusNode: _confirmFocus,
                            suffixIcon: IconButton(
                              tooltip: 'Show or hide password',
                              onPressed: () {
                                setState(() {
                                  hideConfirmPassword =
                                      !hideConfirmPassword;
                                });
                              },
                              icon: Icon(
                                hideConfirmPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: AppColors.secondaryText,
                                size: 21,
                              ),
                            ),
                            errorText: _confirmTouched || _submitted
                                ? _confirmError(confirmPasswordController.text)
                                : null,
                            helperText: (_confirmTouched || _submitted) &&
                                    _confirmError(
                                          confirmPasswordController.text,
                                        ) ==
                                        null
                                ? 'Passwords match.'
                                : null,
                          ),

                          const SizedBox(height: 22),

                          // =================================================
                          // CREATE ACCOUNT BUTTON
                          // =================================================
                          // Always tappable: empty or invalid fields show
                          // their message under the field instead.
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: 1,
                            child: Container(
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
  onPressed: _loading ? null : createAccount,
  style: ElevatedButton.styleFrom(
    backgroundColor: Colors.transparent,
    disabledBackgroundColor: Colors.transparent,
    shadowColor: Colors.transparent,
    foregroundColor: AppColors.onBrand,
    disabledForegroundColor: AppColors.onBrand,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppButtonMetrics.primaryRadius),
    ),
  ),
  child: _loading
      ? const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.onBrand,
          ),
        )
      : const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Create Account',
              style: TextStyle(
                fontSize: AppButtonMetrics.primaryLabelSize,
                fontWeight: AppButtonMetrics.labelWeight,
              ),
            ),
            SizedBox(width: 10),
            Icon(
              Icons.arrow_forward_rounded,
              size: 22,
            ),
          ],
        ),
),
                            ),
                          ),

                          const SizedBox(height: 20),

                          // =================================================
                          // ALREADY WITH US
                          // =================================================
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: AppColors.lightGray,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'Already with us?',
                                  style: TextStyle(
                                    color: AppColors.secondaryText,
                                    fontSize: AppFontSize.caption,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: AppColors.lightGray,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // =================================================
                          // LOGIN BUTTON
                          // =================================================
                          SizedBox(
                            width: double.infinity,
                            height: AppButtonMetrics.secondaryHeight,
                            child: OutlinedButton(
                              onPressed: () async {
                                // Leave the field being typed in. If it kept
                                // the focus, coming back would scroll the
                                // form down to it again.
                                FocusManager.instance.primaryFocus?.unfocus();
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const LoginScreen(),
                                  ),
                                );
                                if (!mounted) return;
                                // Back from Log In: no messages from the last
                                // attempt, and the form starts at the top
                                // again. What was typed stays.
                                setState(() {
                                  _submitted = false;
                                  _nameTouched = false;
                                  _emailTouched = false;
                                  _confirmTouched = false;
                                });
                                if (_scrollController.hasClients) {
                                  _scrollController.jumpTo(0);
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.navyText,
                                side: BorderSide(
                                  color: AppColors.navyText.withValues(
                                    alpha: 0.20,
                                  ),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppButtonMetrics.secondaryRadius),
                                ),
                              ),
                              child: const Text(
                                'Log In',
                                style: TextStyle(
                                  fontSize: AppButtonMetrics.secondaryLabelSize,
                                  fontWeight: AppButtonMetrics.labelWeight,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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

  // ===============================================================
  // REUSABLE TEXT FIELD
  // ===============================================================
  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    Widget? suffixIcon,
    FocusNode? focusNode,
    String? errorText,
    String? helperText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 8),

        TextFormField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscureText,
          keyboardType: keyboardType,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.bodyLarge,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hint,
            errorText: errorText,
            helperText: helperText,
            helperStyle: const TextStyle(
              color: _successColor,
              fontWeight: FontWeight.w600,
            ),
            // يسمح لرسالة شروط كلمة المرور تنعرض على أكثر من سطر
            errorMaxLines: 8,
            hintStyle: TextStyle(
              color: AppColors.secondaryText,
              fontSize: AppFontSize.bodyLarge,
            ),

            prefixIcon: Container(
              margin: const EdgeInsets.all(9),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: Icon(
                icon,
                color: AppColors.tealText,
                size: 20,
              ),
            ),

            suffixIcon: suffixIcon,

            filled: true,
            fillColor: AppColors.softBackground,

            contentPadding: const EdgeInsets.symmetric(
              vertical: 18,
              horizontal: 15,
            ),

            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.row),
              borderSide: BorderSide(
                color: AppColors.lightGray,
              ),
            ),

            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.row),
              borderSide: BorderSide(
                color: AppColors.tealText,
                width: 1.5,
              ),
            ),

            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.row),
              borderSide: const BorderSide(
                color: Colors.redAccent,
              ),
            ),

            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.row),
              borderSide: const BorderSide(
                color: Colors.redAccent,
              ),
            ),
          ),
        ),
      ],
    );
  }
}