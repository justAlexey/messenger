import 'package:models/server_models.dart';
import 'package:repositories/repositories.dart';

import 'bcrypt_password_hasher.dart';
import 'password_hasher.dart';

sealed class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class InvalidCredentialsException extends AuthException {
  const InvalidCredentialsException() : super('Invalid login or password');
}

final class UserAlreadyExistsException extends AuthException {
  const UserAlreadyExistsException() : super('User already exists');
}

final class UserNotFoundException extends AuthException {
  const UserNotFoundException() : super('User not found');
}

/// Регистрация, вход и смена пароля.
///
/// Зависит только от интерфейсов репозиториев и [PasswordHasher],
/// поэтому тестируется без базы и без bcrypt.
class Auth {
  Auth({
    required UserRepository users,
    required UserRecordRepository records,
    PasswordHasher hasher = const BcryptPasswordHasher(),
  }) : _userRepository = users,
       _userRecordRepository = records,
       _passwordHasher = hasher;

  final UserRepository _userRepository;
  final UserRecordRepository _userRecordRepository;
  final PasswordHasher _passwordHasher;

  Future<User> register({
    required String login,
    required String password,
    String? displayName,
  }) async {
    final normalizedLogin = _normalizeLogin(login);
    _ensurePasswordIsNotEmpty(password);

    final User user;
    try {
      user = await _userRepository.createUser(
        userName: normalizedLogin,
        displayName: displayName,
      );
    } on StateError {
      throw const UserAlreadyExistsException();
    }

    try {
      await _userRecordRepository.createUserRecord(
        userId: user.uuid,
        passwordHash: _passwordHasher.hash(password),
      );
    } catch (error, stackTrace) {
      // Компенсация: не оставляем пользователя без учётной записи.
      try {
        await _userRepository.deleteUser(user.uuid);
      } catch (_) {
        // Откат best-effort: исходную ошибку важнее не потерять.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }

    return user;
  }

  Future<User> login({required String login, required String password}) async {
    final normalizedLogin = login.trim();
    if (normalizedLogin.isEmpty || password.isEmpty) {
      throw const InvalidCredentialsException();
    }

    final User user;
    try {
      user = await _userRepository.getUserByLogin(normalizedLogin);
    } on StateError {
      throw const InvalidCredentialsException();
    }

    final UserRecord record;
    try {
      record = await _userRecordRepository.getUserRecordById(user.uuid);
    } on StateError {
      throw const InvalidCredentialsException();
    }

    if (!_passwordHasher.verify(password, record.passwordHash)) {
      throw const InvalidCredentialsException();
    }

    return user;
  }

  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.isEmpty) {
      throw ArgumentError.value(
        newPassword,
        'newPassword',
        'must not be empty',
      );
    }

    final UserRecord record;
    try {
      record = await _userRecordRepository.getUserRecordById(userId);
    } on StateError {
      throw const UserNotFoundException();
    }

    if (currentPassword.isEmpty ||
        !_passwordHasher.verify(currentPassword, record.passwordHash)) {
      throw const InvalidCredentialsException();
    }

    await _userRecordRepository.updatePasswordHash(
      userId,
      _passwordHasher.hash(newPassword),
    );
  }

  String _normalizeLogin(String login) {
    final normalized = login.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(login, 'login', 'must not be empty');
    }
    return normalized;
  }

  void _ensurePasswordIsNotEmpty(String password) {
    if (password.isEmpty) {
      throw ArgumentError.value(password, 'password', 'must not be empty');
    }
  }
}
