import 'package:bcrypt/bcrypt.dart';

import 'password_hasher.dart';

/// bcrypt-реализация [PasswordHasher].
///
/// [logRounds] — log2 числа раундов. 10 по умолчанию — разумный дефолт;
/// в тестах ставь 4, чтобы не ждать.
class BcryptPasswordHasher implements PasswordHasher {
  const BcryptPasswordHasher({this.logRounds = 10});

  final int logRounds;

  @override
  String hash(String password) {
    return BCrypt.hashpw(password, BCrypt.gensalt(logRounds: logRounds));
  }

  @override
  bool verify(String password, String hash) {
    return BCrypt.checkpw(password, hash);
  }
}
