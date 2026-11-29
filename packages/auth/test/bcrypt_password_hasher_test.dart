import 'package:auth/auth.dart';
import 'package:test/test.dart';

void main() {
  // logRounds = 4 — минимальный и быстрый; для тестов самое то.
  const hasher = BcryptPasswordHasher(logRounds: 4);

  test('hashes a password into a bcrypt string', () {
    final hash = hasher.hash('secret');

    expect(hash, isNot('secret'));
    expect(hash, startsWith(r'$2'));
  });

  test('verifies the correct password', () {
    final hash = hasher.hash('secret');

    expect(hasher.verify('secret', hash), isTrue);
  });

  test('rejects a wrong password', () {
    final hash = hasher.hash('secret');

    expect(hasher.verify('wrong', hash), isFalse);
  });

  test('uses a different salt for every hash', () {
    final first = hasher.hash('secret');
    final second = hasher.hash('secret');

    expect(first, isNot(second));
    expect(hasher.verify('secret', first), isTrue);
    expect(hasher.verify('secret', second), isTrue);
  });
}
