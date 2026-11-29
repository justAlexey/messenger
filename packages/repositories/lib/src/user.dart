import 'package:database/server_database.dart';
import 'package:drift/drift.dart';
import 'package:models/models.dart';

/// Контракт хранилища пользователей.
///
/// Сервисы (auth и выше) зависят от этого интерфейса, а не от drift.
abstract interface class UserRepository {
  Future<User> createUser({required String userName, String? displayName});

  Future<User> getUserById(String id);

  Future<User> getUserByLogin(String login);

  Future<User> updateUser(User user);

  Future<void> deleteUser(String id);
}

class DriftUserRepository implements UserRepository {
  DriftUserRepository({required ServerDatabase database}) : _db = database;

  final ServerDatabase _db;

  /// Создаёт пользователя. Пароль сюда не передаётся — за него отвечает
  /// [UserRecordRepository] и auth-слой.
  @override
  Future<User> createUser({
    required String userName,
    String? displayName,
  }) async {
    final existing = await _db.managers.users
        .filter((f) => f.userName.equals(userName))
        .getSingleOrNull();
    if (existing != null) {
      throw StateError('User with userName "$userName" already exists');
    }

    final user = User.create(userName: userName, displayName: displayName);

    return _db.managers.users.createReturning(
      (_) => UsersCompanion.insert(
        uuid: user.uuid,
        userName: user.userName,
        createdAt: user.createdAt,
        displayName: Value(user.displayName),
      ),
    );
  }

  @override
  Future<User> getUserById(String id) {
    return _db.managers.users.filter((f) => f.uuid.equals(id)).getSingle();
  }

  @override
  Future<User> getUserByLogin(String login) {
    return _db.managers.users
        .filter((f) => f.userName.equals(login))
        .getSingle();
  }

  /// Обновляет имя и отображаемое имя. `uuid` и `createdAt` не меняются.
  @override
  Future<User> updateUser(User user) async {
    final affected = await _db.managers.users
        .filter((f) => f.uuid.equals(user.uuid))
        .update(
          (o) => o(
            userName: Value(user.userName),
            displayName: Value(user.displayName),
          ),
        );

    if (affected == 0) {
      throw StateError('User with id ${user.uuid} not found');
    }

    return getUserById(user.uuid);
  }

  /// Удаляет пользователя и его учётную запись.
  ///
  /// Сообщения и участие в чатах не трогаем — это отдельная политика.
  /// Пока внешние ключи в SQLite выключены, запись `user_records` чистим руками.
  @override
  Future<void> deleteUser(String id) async {
    await _db.transaction(() async {
      final affected = await _db.managers.users
          .filter((f) => f.uuid.equals(id))
          .delete();
      if (affected == 0) {
        throw StateError('User with id $id not found');
      }

      await _db.managers.userRecords
          .filter((f) => f.userId.uuid.equals(id))
          .delete();
    });
  }
}
