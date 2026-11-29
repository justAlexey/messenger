import 'package:database/server_database.dart';
import 'package:drift/drift.dart';
import 'package:models/server_models.dart';

/// Контракт хранилища учётных записей (паролей).
///
/// Принимает уже готовый хеш: хеширование — не дело репозитория.
abstract interface class UserRecordRepository {
  Future<UserRecord> createUserRecord({
    required String userId,
    required String passwordHash,
  });

  Future<UserRecord> getUserRecordById(String id);

  Future<UserRecord> getUserRecordByLogin(String login);

  Future<UserRecord> updateUserRecord(UserRecord record);

  Future<UserRecord> updatePasswordHash(String userId, String passwordHash);

  Future<void> deleteUserRecord(String userId);
}

class DriftUserRecordRepository implements UserRecordRepository {
  DriftUserRecordRepository({required ServerDatabase database})
    : _db = database;

  final ServerDatabase _db;

  /// Создаёт учётную запись для существующего пользователя.
  @override
  Future<UserRecord> createUserRecord({
    required String userId,
    required String passwordHash,
  }) async {
    final user = await _db.managers.users
        .filter((f) => f.uuid.equals(userId))
        .getSingleOrNull();
    if (user == null) {
      throw StateError('User with id $userId not found');
    }

    final existing = await _db.managers.userRecords
        .filter((f) => f.userId.uuid.equals(userId))
        .getSingleOrNull();
    if (existing != null) {
      throw StateError('UserRecord for user $userId already exists');
    }

    return _db.managers.userRecords.createReturning(
      (_) => UserRecordsCompanion.insert(
        userId: userId,
        passwordHash: passwordHash,
      ),
    );
  }

  @override
  Future<UserRecord> getUserRecordById(String id) {
    return _db.managers.userRecords
        .filter((f) => f.userId.uuid.equals(id))
        .getSingle();
  }

  @override
  Future<UserRecord> getUserRecordByLogin(String login) {
    return _db.managers.userRecords
        .filter((f) => f.userId.userName.equals(login))
        .getSingle();
  }

  @override
  Future<UserRecord> updateUserRecord(UserRecord record) async {
    final affected = await _db.managers.userRecords
        .filter((f) => f.userId.uuid.equals(record.userId))
        .update((o) => o(passwordHash: Value(record.passwordHash)));

    if (affected == 0) {
      throw StateError('UserRecord for user ${record.userId} not found');
    }

    return getUserRecordById(record.userId);
  }

  @override
  Future<UserRecord> updatePasswordHash(String userId, String passwordHash) {
    return updateUserRecord(
      UserRecord(userId: userId, passwordHash: passwordHash),
    );
  }

  @override
  Future<void> deleteUserRecord(String userId) async {
    final affected = await _db.managers.userRecords
        .filter((f) => f.userId.uuid.equals(userId))
        .delete();

    if (affected == 0) {
      throw StateError('UserRecord for user $userId not found');
    }
  }
}
