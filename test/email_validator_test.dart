import 'package:flutter_test/flutter_test.dart';
import 'package:mleko/utils/email_validator.dart';

void main() {
  group('EmailValidator', () {
    test('prihvata uobičajene validne adrese', () {
      expect(EmailValidator.isValid('korisnik@example.com'), isTrue);
      expect(EmailValidator.isValid('  korisnik.ime@domacin.rs  '), isTrue);
      expect(EmailValidator.isValid('a+b@gmail.com'), isTrue);
    });

    test('odbija očigledno nevalidne formate', () {
      expect(EmailValidator.isValid(''), isFalse);
      expect(EmailValidator.isValid('nema-at-znaka'), isFalse);
      expect(EmailValidator.isValid('razmak u@adresi.rs'), isFalse);
      expect(EmailValidator.isValid('nedostaje-tld@domen'), isFalse);
      expect(EmailValidator.isValid('@domen.rs'), isFalse);
      expect(EmailValidator.isValid('korisnik@'), isFalse);
    });
  });
}
