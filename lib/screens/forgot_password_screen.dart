import 'package:firebase_auth/firebase_auth.dart';
import 'package:masra/services/password_reset_email_service.dart';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_button_metrics.dart';
import '../theme/app_radii.dart';
import '../theme/app_shadows.dart';
import '../theme/app_text_styles.dart';
import '../utils/validators.dart';
import 'login_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  final emailController = TextEditingController();

  bool _loading = false;

  late AnimationController _backgroundController;
  late Animation<double> _backgroundAnimation;

  // Back / Back to Log In: if this screen was opened on its own, go to
  // Log In instead of popping to an empty (black) screen.
  void _leave() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    }
  }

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
    super.dispose();
  }
  // ===============================================================
  // SEND RESET LINK
  // ===============================================================
  // Same message whether or not the email has an account,
  // so the page never reveals which emails are registered.
  static const _neutralSuccessMessage =
      'If an account exists for this email, a password reset link has been sent.';

  Future<void> sendResetLink() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      final email = emailController.text.trim();

      // The Masra-designed email first. If that service is not available,
      // Firebase sends its own (plain) reset email instead.
      final sentByMasra = await PasswordResetEmailService().send(email);
      if (!sentByMasra) {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      }
      _showMessage(_neutralSuccessMessage);
    } on FirebaseAuthException catch (e) {
      // user-not-found only happens when Email Enumeration Protection
      // is off; still show the neutral message.
      if (e.code == 'user-not-found') {
        _showMessage(_neutralSuccessMessage);
        return;
      }

      final message = switch (e.code) {
        'invalid-email' => 'Enter a valid email address.',
        'network-request-failed' =>
          'No internet connection. Please try again.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        _ => 'Something went wrong. Please try again.',
      };
      _showMessage(message, isError: true);
    } catch (_) {
      _showMessage('Something went wrong. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ===============================================================
  // SNACKBAR MESSAGE (success / error) - same style as Log In
  // ===============================================================
  void _showMessage(String title, {bool isError = false}) {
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
        duration: Duration(seconds: isError ? 3 : 5),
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
              child: Text(
                title,
                style: TextStyle(
                  color: AppColors.navyText,
                  fontSize: AppFontSize.bodyLarge,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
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
          // =========================
          // TOP GRADIENT
          // =========================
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

          // =========================
          // ANIMATED CIRCLES
          // =========================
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

          // =========================
          // PAGE CONTENT
          // =========================
          SafeArea(
            child: SingleChildScrollView(
              
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                    ),
                    child: Column(
                      children: [
                        // =========================
                        // BACK BUTTON
                        // =========================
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
                              onPressed: _leave,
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

                  // =========================
                  // BOTTOM SHEET
                  // =========================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      30,
                      24,
                      35,
                    ),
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
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          // TEAL ACCENT
                          Container(
                            width: 42,
                            height: 5,
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              borderRadius:
                                  BorderRadius.circular(AppRadii.card),
                            ),
                          ),

                          const SizedBox(height: 16),

                          Text(
                            'Forgot Password?',
                            style: TextStyle(
                              color: AppColors.navyText,
                              fontSize: AppFontSize.pageTitle,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                            ),
                          ),

                          const SizedBox(height: 7),

                          Text(
                            "Enter the email address associated with your account and we'll send you a link to reset your password.",
                            style: TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: AppFontSize.bodyLarge,
                              height: 1.45,
                            ),
                          ),

                          const SizedBox(height: 28),

                          // =========================
                          // EMAIL FIELD
                          // Format only, so any existing account can
                          // reset its password
                          // =========================
                          _buildField(
                            controller: emailController,
                            label: 'Email Address',
                            hint: Validators.emailHint,
                            icon: Icons.mail_outline_rounded,
                            keyboardType:
                                TextInputType.emailAddress,
                            validator: Validators.existingEmail,
                          ),

                          const SizedBox(height: 28),

                          // =========================
                          // SEND BUTTON
                          // Always tappable: an empty or invalid email shows
                          // its message under the field instead.
                          // =========================
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: 1,
                            child: Container(
                            width: double.infinity,
                            height: AppButtonMetrics.primaryHeight,
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(AppButtonMetrics.primaryRadius),
                              gradient:
                                  LinearGradient(
                                colors: [
                                  AppColors.navy,
                                  AppColors.secondaryNavy,
                                  AppColors.teal,
                                ],
                              ),
                              boxShadow: AppShadows.buttonGlow,
                            ),
                            child: ElevatedButton(
                              onPressed: _loading ? null : sendResetLink,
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
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(
                                    AppButtonMetrics.primaryRadius,
                                  ),
                                ),
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 23,
                                      height: 23,
                                      child: CircularProgressIndicator(
                                        color: AppColors.onBrand,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : const Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'Send Reset Link',
                                    style: TextStyle(
                                      fontSize: AppButtonMetrics.primaryLabelSize,
                                      fontWeight:
                                          AppButtonMetrics.labelWeight,
                                    ),
                                  ),
                                  SizedBox(width: 10),
                                  Icon(
                                    Icons
                                        .arrow_forward_rounded,
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          ),

                          const SizedBox(height: 26),

                          // =========================
                          // BACK TO LOGIN
                          // =========================
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color:
                                      AppColors.lightGray,
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'Remember your password?',
                                  style: TextStyle(
                                    color: AppColors
                                        .secondaryText,
                                    fontSize: AppFontSize.caption,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color:
                                      AppColors.lightGray,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 20),

                          SizedBox(
                            width: double.infinity,
                            height: AppButtonMetrics.secondaryHeight,
                            child: OutlinedButton(
                              onPressed: _leave,
                              style:
                                  OutlinedButton.styleFrom(
                                foregroundColor:
                                    AppColors.navyText,
                                side: BorderSide(
                                  color: AppColors.navyText
                                      .withValues(
                                    alpha: 0.20,
                                  ),
                                ),
                                shape:
                                    RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(
                                    AppButtonMetrics.secondaryRadius,
                                  ),
                                ),
                              ),
                              child: const Text(
                                'Back to Log In',
                                style: TextStyle(
                                  fontSize: AppButtonMetrics.secondaryLabelSize,
                                  fontWeight:
                                      AppButtonMetrics.labelWeight,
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

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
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
          keyboardType: keyboardType,
          validator: validator,
          // Live: re-validates on every change once the user has typed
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
                color:
                    AppColors.teal.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: Icon(
                icon,
                color: AppColors.tealText,
                size: 20,
              ),
            ),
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