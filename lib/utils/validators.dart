// ============================================================
// SHARED FORM VALIDATORS
// Same rules and messages on every form (Sign Up, Log In,
// Forgot / Reset Password, Profile edit sheets).
// A new email address (Sign Up, Change Email) must also use an
// allowed domain (allowed_email_domains.dart); the address of an
// existing account (Log In, Forgot Password) is checked for format
// only.
// Each returns the error message, or null when the value is valid.
// ============================================================

import 'allowed_email_domains.dart';
import 'email_domain_check.dart';

export 'password_validator.dart';

class Validators {
  Validators._();

  static const String emailHint = 'name@gmail.com';

  /// The error for an address that is not in email format.
  static const String invalidEmailMessage = 'Enter a valid email address.';

  /// The error for a new address whose domain is not allowed (or, with the
  /// list switched off, looks like a misspelt provider domain). The same
  /// words as the format error and no suggestion, as the owner chose; its
  /// own constant, so it can change on its own.
  static const String emailDomainMessage = 'Enter a valid email address.';

  // No empty parts: rejects "a@b..com", ".a@b.com" and "a.@b.com"
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9_%+-]+(\.[A-Za-z0-9_%+-]+)*@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$',
  );

  static String? required(String? value, String message) {
    if (value == null || value.trim().isEmpty) return message;
    return null;
  }

  static String? fullName(String? value) =>
      required(value, 'Name is required.');

  /// For a new address (Sign Up, Change Email): the format, then the
  /// allowed list of domains.
  static String? email(String? value) {
    final formatError = existingEmail(value);
    if (formatError != null) return formatError;

    final address = value!.trim();
    final domain = address.substring(address.lastIndexOf('@') + 1);
    // Every misspelt provider domain is outside the allowed list, so the
    // misspelling check is only needed when the list is switched off.
    final rejected = AllowedEmailDomains.enabled
        ? !AllowedEmailDomains.isAllowed(domain)
        : EmailDomainCheck.isProviderTypo(domain);
    if (rejected) return emailDomainMessage;
    return null;
  }

  /// For the address of an account that already exists (Log In, Forgot
  /// Password): format only, so no account is ever locked out.
  static String? existingEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email address is required.';
    }
    if (!_emailRegex.hasMatch(value.trim())) {
      return invalidEmailMessage;
    }
    return null;
  }

  // Any password that only needs to be filled in (Log In, re-auth).
  // Not trimmed: a password of spaces is still a value.
  static String? enteredPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required.';
    return null;
  }

  static String? confirmPassword(
    String? value,
    String password, {
    String requiredMessage = 'Please confirm your password.',
  }) {
    if (value == null || value.isEmpty) return requiredMessage;
    if (value != password) return "Passwords don't match.";
    return null;
  }
}
