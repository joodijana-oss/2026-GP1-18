import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:masra/services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_button_metrics.dart';
import '../theme/app_radii.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';
import '../utils/validators.dart';
import 'forgot_password_screen.dart';
import 'home_screen.dart';
import 'onboarding_screen.dart';
import 'profile_setup_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool hidePassword = true;
  bool _loading = false;

  late AnimationController _backgroundController;
  late Animation<double> _backgroundAnimation;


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

  @override
  void dispose() {
    _backgroundController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // Back / Sign Up: Log In is sometimes the only screen (after a password
  // reset link), so popping would leave a black screen.
  void _leave(Widget fallback) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => fallback),
      );
    }
  }

  // ===============================================================
  // LOGIN
  // ===============================================================
  Future<void> login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      // 1) رفض حساب الأدمن: يدخل من الداشبورد بس
      final token = await cred.user!.getIdTokenResult();
      if (token.claims?['admin'] == true) {
        await FirebaseAuth.instance.signOut();
        _showMessage(
          'This account can only be used on the admin dashboard.',
          isError: true,
        );
        return;
      }

      // 2) هل البروفايل مكتمل؟
      final data = await UserService().getUser();
      final completed = data?['profileCompleted'] == true;

      // 3) بعد تغيير الإيميل: نحدّث الإيميل في Firestore عشان يطابق Auth
      final authEmail = cred.user!.email;
      if (data != null && authEmail != null && data['email'] != authEmail) {
        try {
          await UserService().updateUser({'email': authEmail});
        } catch (e) {
          debugPrint('EMAIL SYNC ERROR: $e');
        }
      }

      _showMessage('Logged in successfully!');

      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (context) =>
              completed ? const HomeScreen() : const ProfileSetupScreen(),
        ),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      // Sign-in may have succeeded before the error (e.g. reading the
      // token), so never leave a half signed-in session behind.
      if (FirebaseAuth.instance.currentUser != null) {
        await FirebaseAuth.instance.signOut();
      }
      final message = switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'Incorrect email address or password.',
        'invalid-email' => 'Enter a valid email address.',
        'user-disabled' =>
          'This account has been disabled. Please contact support.',
        'network-request-failed' =>
          'No internet connection. Please try again.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        _ => 'Something went wrong. Please try again.',
      };
      _showMessage(message, isError: true);
    } catch (_) {
      // لو فشلت قراءة البيانات، نطلعه عشان ما يعلق نص مسجل
      await FirebaseAuth.instance.signOut();
      _showMessage('Something went wrong. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ===============================================================
  // SNACKBAR MESSAGE (success / error)
  // ===============================================================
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
                color: isError
                    ? const Color(0xFFFDECEC)
                    : const Color(0xFFE4F6EF),
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: Icon(
                isError ? Icons.error_outline_rounded : Icons.check_rounded,
                color: isError
                    ? const Color(0xFFD64545)
                    : const Color(0xFF23966F),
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
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: AppFontSize.caption,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 5),
            IconButton(
              tooltip: 'Close',
              onPressed: () =>
                  ScaffoldMessenger.of(context).hideCurrentSnackBar(),
              icon: Icon(
                Icons.close_rounded,
                color: AppColors.secondaryText,
                size: 19,
              ),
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
              child: Column(
                children: [
                  // =================================================
                  // TOP SECTION
                  // =================================================
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: 43,
                            height: 43,
                            decoration: BoxDecoration(
                              color: AppColors.onBrand.withValues(
                                alpha: 0.13,
                              ),
                              borderRadius: BorderRadius.circular(AppRadii.field),
                              border: Border.all(
                                color: AppColors.onBrand.withValues(
                                  alpha: 0.20,
                                ),
                              ),
                            ),
                            child: IconButton(
                              tooltip: 'Back',
                              onPressed: () => _leave(const OnboardingScreen()),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: AppColors.onBrand,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 95),
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),

                  // =================================================
                  // FORM SHEET
                  // =================================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(AppRadii.headerCurve),
                        topRight: Radius.circular(AppRadii.headerCurve),
                      ),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 5,
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              borderRadius: BorderRadius.circular(AppRadii.card),
                            ),
                          ),

                          const SizedBox(height: 16),

                          Text(
                            'Log In',
                            style: TextStyle(
                              color: AppColors.navyText,
                              fontSize: AppFontSize.pageTitle,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                            ),
                          ),

                          const SizedBox(height: 7),

                          Text(
                            'Log in to continue your career journey with Masra.',
                            style: TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: AppFontSize.bodyLarge,
                              height: 1.45,
                            ),
                          ),

                          const SizedBox(height: 27),

                          // =================================================
                          // EMAIL (format only: the account already exists)
                          // =================================================
                          _buildField(
                            controller: emailController,
                            label: 'Email Address',
                            hint: Validators.emailHint,
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            validator: Validators.existingEmail,
                          ),

                          const SizedBox(height: 17),

                          // =================================================
                          // PASSWORD
                          // =================================================
                          _buildField(
                            controller: passwordController,
                            label: 'Password',
                            hint: 'Enter your password',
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
                            validator: Validators.enteredPassword,
                          ),

                          const SizedBox(height: 10),

                          // =================================================
                          // FORGOT PASSWORD
                          // =================================================
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const ForgotPasswordScreen(),
                                  ),
                                );
                              },
                              child: Text(
                                'Forgot Password?',
                                style: TextStyle(
                                  color: AppColors.tealText,
                                  fontSize: AppButtonMetrics.textLabelSize,
                                  fontWeight: AppButtonMetrics.labelWeight,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // =================================================
                          // LOGIN BUTTON
                          // =================================================
                          // Always tappable: an empty or invalid field shows
                          // its message under the field instead.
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
                              onPressed: _loading ? null : login,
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
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'Log In',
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

                          const SizedBox(height: 25),

                          // =================================================
                          // DON'T HAVE ACCOUNT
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
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Text(
                                  "Don't have an account?",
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

                          const SizedBox(height: 20),

                          // =================================================
                          // SIGN UP BUTTON
                          // =================================================
                          SizedBox(
                            width: double.infinity,
                            height: AppButtonMetrics.secondaryHeight,
                            child: OutlinedButton(
                              onPressed: () => _leave(const SignupScreen()),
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
                                'Sign Up',
                                style: TextStyle(
                                  fontSize: AppButtonMetrics.secondaryLabelSize,
                                  fontWeight: AppButtonMetrics.labelWeight,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 10),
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
    String? Function(String?)? validator,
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
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          // Live: re-validates on every change once the user has typed,
          // untouched fields show no error
          autovalidateMode: AutovalidateMode.onUserInteraction,
          style: TextStyle(
            color: AppColors.navyText,
            fontSize: AppFontSize.bodyLarge,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hint,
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