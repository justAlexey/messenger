import 'package:database/server_database.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:models/server_models.dart';
import 'package:repositories/repositories.dart';
import 'package:test/test.dart';

void main() {
  late ServerDatabase db;
  late UserRepository users;
  late UserRecordRepository records;

  // Одна чистая база на каждый тест: никаких зависимостей от порядка запуска.
  setUp(() {
    db = ServerDatabase.memory();
    users = DriftUserRepository(database: db);
    records = DriftUserRecordRepository(database: db);
  });
  tearDown(() => db.close());

  group('UserRepository', () {
    group('createUser', () {
      test('creates a user and persists it', () async {
        final created = await users.createUser(
          userName: 'alice',
          displayName: 'Alice',
        );

        expect(created.uuid, isNotEmpty);
        expect(created.userName, 'alice');
        expect(created.displayName, 'Alice');
        expect(await users.getUserById(created.uuid), created);
      });

      test('creates a user without a displayName', () async {
        final created = await users.createUser(userName: 'alice');

        expect(created.displayName, isNull);
        expect(await users.getUserByLogin('alice'), created);
      });

      test('rejects a duplicate userName', () async {
        await users.createUser(userName: 'alice');

        await expectLater(
          users.createUser(userName: 'alice'),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('getUserById', () {
      test('returns the stored user', () async {
        final alice = await _insertUser(
          db,
          uuid: 'u1',
          userName: 'alice',
          displayName: 'Alice',
        );

        expect(await users.getUserById('u1'), alice);
      });

      test('returns only the requested user when several exist', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        final bob = await _insertUser(db, uuid: 'u2', userName: 'bob');

        expect(await users.getUserById('u2'), bob);
      });

      test('throws StateError when the user does not exist', () async {
        // Характеризация текущего контракта: getSingle() бросает, а не null.
        await expectLater(
          users.getUserById('missing'),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('getUserByLogin', () {
      test('returns the user by userName', () async {
        final alice = await _insertUser(db, uuid: 'u1', userName: 'alice');

        expect(await users.getUserByLogin('alice'), alice);
      });

      test('throws StateError when the login is unknown', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');

        await expectLater(
          users.getUserByLogin('bob'),
          throwsA(isA<StateError>()),
        );
      });

      test('is case-sensitive', () async {
        // Документируем текущее поведение. Если нужен case-insensitive логин —
        // сначала меняем реализацию, потом этот тест.
        await _insertUser(db, uuid: 'u1', userName: 'alice');

        await expectLater(
          users.getUserByLogin('Alice'),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('updateUser', () {
      test('updates userName and displayName', () async {
        final alice = await _insertUser(
          db,
          uuid: 'u1',
          userName: 'alice',
          displayName: 'Alice',
        );

        final updated = await users.updateUser(
          alice.copyWith(userName: 'alice2', displayName: 'Alice Cooper'),
        );

        expect(updated.uuid, 'u1');
        expect(updated.userName, 'alice2');
        expect(updated.displayName, 'Alice Cooper');
        expect(await users.getUserById('u1'), updated);
      });

      test('does not change createdAt', () async {
        final alice = await _insertUser(db, uuid: 'u1', userName: 'alice');

        final updated = await users.updateUser(
          alice.copyWith(
            userName: 'alice2',
            createdAt: DateTime.utc(2030, 1, 1),
          ),
        );

        expect(updated.createdAt, alice.createdAt);
      });

      test('clears displayName when it is set to null', () async {
        final alice = await _insertUser(
          db,
          uuid: 'u1',
          userName: 'alice',
          displayName: 'Alice',
        );

        final updated = await users.updateUser(
          alice.copyWith(displayName: null),
        );

        expect(updated.displayName, isNull);
        expect(await users.getUserById('u1'), updated);
      });

      test('does not touch other users', () async {
        final alice = await _insertUser(db, uuid: 'u1', userName: 'alice');
        final bob = await _insertUser(db, uuid: 'u2', userName: 'bob');

        await users.updateUser(bob.copyWith(displayName: 'Bobby'));

        expect(await users.getUserById('u1'), alice);
      });

      test('throws StateError when the user does not exist', () async {
        final ghost = User(
          uuid: 'missing',
          userName: 'ghost',
          createdAt: DateTime.utc(2026, 1, 1),
        );

        await expectLater(users.updateUser(ghost), throwsA(isA<StateError>()));
      });

      test('rejects a userName that is already taken', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        final bob = await _insertUser(db, uuid: 'u2', userName: 'bob');

        await expectLater(
          users.updateUser(bob.copyWith(userName: 'alice')),
          throwsA(isA<Exception>()),
        );
      });
    });

    group('deleteUser', () {
      test('deletes the user', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');

        await users.deleteUser('u1');

        await expectLater(users.getUserById('u1'), throwsA(isA<StateError>()));
      });

      test('deletes the associated user record', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        await _insertUserRecord(db, userId: 'u1', passwordHash: 'hash');

        await users.deleteUser('u1');

        final record = await db.managers.userRecords
            .filter((f) => f.userId.uuid.equals('u1'))
            .getSingleOrNull();
        expect(record, isNull);
      });

      test('throws StateError when the user does not exist', () async {
        await expectLater(
          users.deleteUser('missing'),
          throwsA(isA<StateError>()),
        );
      });

      test('does not touch other users', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        final bob = await _insertUser(db, uuid: 'u2', userName: 'bob');

        await users.deleteUser('u1');

        expect(await users.getUserById('u2'), bob);
      });
    });
  });

  group('UserRecordRepository', () {
    group('createUserRecord', () {
      test('creates a record for an existing user', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');

        final record = await records.createUserRecord(
          userId: 'u1',
          passwordHash: 'hash',
        );

        expect(record.userId, 'u1');
        expect(record.passwordHash, 'hash');
        expect(await records.getUserRecordById('u1'), record);
      });

      test('rejects a record for an unknown user', () async {
        await expectLater(
          records.createUserRecord(userId: 'ghost', passwordHash: 'hash'),
          throwsA(isA<StateError>()),
        );
      });

      test('rejects a second record for the same user', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        await records.createUserRecord(userId: 'u1', passwordHash: 'hash-1');

        await expectLater(
          records.createUserRecord(userId: 'u1', passwordHash: 'hash-2'),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('getUserRecordById', () {
      test('returns the password hash stored for the user', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        final record = await _insertUserRecord(
          db,
          userId: 'u1',
          passwordHash: 'hash',
        );

        expect(await records.getUserRecordById('u1'), record);
      });

      test('throws StateError when the user has no record', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');

        await expectLater(
          records.getUserRecordById('u1'),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('getUserRecordByLogin', () {
      test('finds the record through the user relation', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        final record = await _insertUserRecord(
          db,
          userId: 'u1',
          passwordHash: 'alice-hash',
        );

        expect(await records.getUserRecordByLogin('alice'), record);
      });

      test('returns the matching record among several users', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        await _insertUser(db, uuid: 'u2', userName: 'bob');
        await _insertUserRecord(db, userId: 'u1', passwordHash: 'alice-hash');
        final bobRecord = await _insertUserRecord(
          db,
          userId: 'u2',
          passwordHash: 'bob-hash',
        );

        expect(await records.getUserRecordByLogin('bob'), bobRecord);
      });

      test('throws StateError when the login is unknown', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        await _insertUserRecord(db, userId: 'u1', passwordHash: 'hash');

        await expectLater(
          records.getUserRecordByLogin('bob'),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('updateUserRecord', () {
      test('updates the password hash', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        final record = await _insertUserRecord(
          db,
          userId: 'u1',
          passwordHash: 'old-hash',
        );

        final updated = await records.updateUserRecord(
          record.copyWith(passwordHash: 'new-hash'),
        );

        expect(updated.passwordHash, 'new-hash');
        expect(await records.getUserRecordById('u1'), updated);
      });

      test('throws StateError when the record does not exist', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');

        await expectLater(
          records.updateUserRecord(
            UserRecord(userId: 'u1', passwordHash: 'new-hash'),
          ),
          throwsA(isA<StateError>()),
        );
      });
    });

    group('updatePasswordHash', () {
      test('updates the hash through the convenience method', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        await _insertUserRecord(db, userId: 'u1', passwordHash: 'old-hash');

        final updated = await records.updatePasswordHash('u1', 'new-hash');

        expect(updated.userId, 'u1');
        expect(updated.passwordHash, 'new-hash');
      });
    });

    group('deleteUserRecord', () {
      test('deletes the record', () async {
        await _insertUser(db, uuid: 'u1', userName: 'alice');
        await _insertUserRecord(db, userId: 'u1', passwordHash: 'hash');

        await records.deleteUserRecord('u1');

        final record = await db.managers.userRecords
            .filter((f) => f.userId.uuid.equals('u1'))
            .getSingleOrNull();
        expect(record, isNull);
      });

      test('throws StateError when the record does not exist', () async {
        await expectLater(
          records.deleteUserRecord('missing'),
          throwsA(isA<StateError>()),
        );
      });

      test('keeps the user intact', () async {
        final alice = await _insertUser(db, uuid: 'u1', userName: 'alice');
        await _insertUserRecord(db, userId: 'u1', passwordHash: 'hash');

        await records.deleteUserRecord('u1');

        expect(await users.getUserById('u1'), alice);
      });
    });
  });
}

// -----------------------------------------------------------------------------
// Сидим данные напрямую через drift: фикстуры не должны идти через тот же
// репозиторий, который тестируется, иначе падение create уронит и read-тесты.
// -----------------------------------------------------------------------------

Future<User> _insertUser(
  ServerDatabase db, {
  required String uuid,
  required String userName,
  String? displayName,
}) async {
  final user = User(
    uuid: uuid,
    userName: userName,
    createdAt: DateTime.utc(2026, 1, 1),
    displayName: displayName,
  );

  await db.managers.users.create(
    (o) => UsersCompanion.insert(
      uuid: user.uuid,
      userName: user.userName,
      createdAt: user.createdAt,
      displayName: Value(user.displayName),
    ),
  );

  return user;
}

Future<UserRecord> _insertUserRecord(
  ServerDatabase db, {
  required String userId,
  required String passwordHash,
}) async {
  final record = UserRecord(userId: userId, passwordHash: passwordHash);

  await db.managers.userRecords.create(
    (o) => UserRecordsCompanion.insert(
      userId: record.userId,
      passwordHash: record.passwordHash,
    ),
  );

  return record;
}
