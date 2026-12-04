// ============================================================
// ALLOWED EMAIL DOMAINS
// A new email address (Sign Up, Change Email) must come from one
// of these mail providers or from a Saudi university or
// government domain, so a made-up or mistyped domain is refused.
// Log In and Forgot Password do not use this file, so an account
// made with any other domain is never locked out.
// No Flutter import, so a tool run with dart run can use it too.
// ============================================================

class AllowedEmailDomains {
  AllowedEmailDomains._();

  /// The one switch: false brings back the earlier rule, which accepts
  /// any domain in email format unless it looks like a misspelt mail
  /// provider domain (email_domain_check.dart).
  static const bool enabled = true;

  /// The only mail provider domains a new address may use, exactly as
  /// written: no subdomain of them and no other ending.
  static const Set<String> domains = {
    'gmail.com',
    'hotmail.com',
    'outlook.com',
    'yahoo.com',
    'icloud.com',
  };

  /// Saudi university and government domains, at any depth. The leading
  /// dot makes the ending a whole label, so a name that only ends in
  /// these letters does not count.
  static const List<String> endings = ['.edu.sa', '.gov.sa'];

  /// Whether a new address may use [domain].
  ///
  /// Expects a domain that already passed the format check in
  /// Validators.existingEmail: on its own this does not reject empty
  /// labels, spaces or letters outside A to Z.
  static bool isAllowed(String domain) {
    final cleaned = domain.trim().toLowerCase();
    if (domains.contains(cleaned)) return true;
    for (final ending in endings) {
      // Longer than the ending, so the ending alone is not enough
      if (cleaned.endsWith(ending) && cleaned.length > ending.length) {
        return true;
      }
    }
    return false;
  }
}
