/// Kanonska klijentska validacija email adrese.
///
/// Namerno permisivna (ne pokriva punu RFC 5322 gramatiku) — server
/// (GoTrue) je autoritativni validator; ovo je UX brana protiv očiglednih
/// grešaka (razmaci, nedostajući domen ili TLD) i jedinstvena tačka
/// pravila za sve forme i servise.
class EmailValidator {
  EmailValidator._();

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Da li je [email] validan klijentski format (trima se razmaci).
  static bool isValid(String email) => _emailRegex.hasMatch(email.trim());
}
