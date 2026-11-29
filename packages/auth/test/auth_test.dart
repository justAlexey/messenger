import 'package:auth/auth.dart';
import 'package:models/server_models.dart';
import 'package:repositories/repositories.dart';
import 'package:test/test.dart';

void main() {
  late FakeUserRepository users;
  late FakeUserRecordRepository records;
  late Auth auth;

  setUp(() {
    users = FakeUserRepository();
    records = FakeUserRecordRepository();
    auth = Auth(users: users, records: records, hasher: FakePasswordHasher());
  });

  group('register', () {
    test('creates a user and stores a hashed password', () async {
      final user = await auth.register(
        login: 'alice',
        password: 'secret',
        displayName: 'Alice',
      );

      expect(user.userName, 'alice');
      expect(user.displayName, 'Alice');

      final record = await records.getUserRecordById(user.uuid);
      expect(record.passwordHash, 'hashed:secret');
      expect(record.passwordHash, isNot('secret'));
    });

    test('trims the login', () async {
      final user = await auth.register(login: '  alice  ', password: 'secret');

      expect(user.userName, 'alice');
    });

    test('rejects a duplicate login', () async {
      await auth.register(login: 'alice', password: 'secret');

      await expectLater(
        auth.register(login: 'alice', password: 'other'),
        throwsA(isA<UserAlreadyExistsException>()),
      );
    });

    test('rejects an empty login', () async {
      await expectLater(
        auth.register(login: '   ', password: 'secret'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects an empty password', () async {
      await expectLater(
        auth.register(login: 'alice', password: ''),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rolls back the user when the record cannot be created', () async {
      records.failOnCreate = true;

      await expectLater(
        auth.register(login: 'alice', password: 'secret'),
        throwsA(isA<StateError>()),
      );

      await expectLater(users.getUserById('u1'), throwsA(isA<StateError>()));
    });
  });

  group('login', () {
    test('returns the user for valid credentials', () async {
      final registered = await auth.register(
        login: 'alice',
        password: 'secret',
      );

      expect(await auth.login(login: 'alice', password: 'secret'), registered);
    });

    test('rejects a wrong password', () async {
      await auth.register(login: 'alice', password: 'secret');

      await expectLater(
        auth.login(login: 'alice', password: 'wrong'),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });

    test('rejects an unknown login', () async {
      await expectLater(
        auth.login(login: 'ghost', password: 'secret'),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });

    test('rejects a user without a password record', () async {
      final user = await auth.register(login: 'alice', password: 'secret');
      await records.deleteUserRecord(user.uuid);

      await expectLater(
        auth.login(login: 'alice', password: 'secret'),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });

    test('rejects empty input', () async {
      await expectLater(
        auth.login(login: '', password: 'secret'),
        throwsA(isA<InvalidCredentialsException>()),
      );
      await expectLater(
        auth.login(login: 'alice', password: ''),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });
  });

  group('changePassword', () {
    test('changes the password when the current one is correct', () async {
      final user = await auth.register(login: 'alice', password: 'old');

      await auth.changePassword(
        userId: user.uuid,
        currentPassword: 'old',
        newPassword: 'new',
      );

      expect(await auth.login(login: 'alice', password: 'new'), user);
      await expectLater(
        auth.login(login: 'alice', password: 'old'),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });

    test('rejects a wrong current password', () async {
      final user = await auth.register(login: 'alice', password: 'old');

      await expectLater(
        auth.changePassword(
          userId: user.uuid,
          currentPassword: 'wrong',
          newPassword: 'new',
        ),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });

    test('throws UserNotFoundException for an unknown user', () async {
      await expectLater(
        auth.changePassword(
          userId: 'ghost',
          currentPassword: 'old',
          newPassword: 'new',
        ),
        throwsA(isA<UserNotFoundException>()),
      );
    });

    test('rejects an empty new password', () async {
      final user = await auth.register(login: 'alice', password: 'old');

      await expectLater(
        auth.changePassword(
          userId: user.uuid,
          currentPassword: 'old',
          newPassword: '',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}

class FakePasswordHasher implements PasswordHasher {
  @override
  String hash(String password) => 'hashed:$password';

  @override
  bool verify(String password, String hash) => hash == 'hashed:$password';
}

class FakeUserRepository implements UserRepository {
  final _users = <String, User>{};

  @override
  Future<User> createUser({
    required String userName,
    String? displayName,
  }) async {
    if (_users.values.any((user) => user.userName == userName)) {
      throw StateError('User with userName "$userName" already exists');
    }

    final user = User(
      uuid: 'u${_users.length + 1}',
      userName: userName,
      createdAt: DateTime.utc(2026, 1, 1),
      displayName: displayName,
    );
    _users[user.uuid] = user;
    return user;
  }

  @override
  Future<User> getUserById(String id) async {
    final user = _users[id];
    if (user == null) {
      throw StateError('User with id $id not found');
    }
    return user;
  }

  @override
  Future<User> getUserByLogin(String login) async {
    for (final user in _users.values) {
      if (user.userName == login) {
        return user;
      }
    }
    throw StateError('User with login "$login" not found');
  }

  @override
  Future<User> updateUser(User user) async {
    if (!_users.containsKey(user.uuid)) {
      throw StateError('User with id ${user.uuid} not found');
    }
    _users[user.uuid] = user;
    return user;
  }

  @override
  Future<void> deleteUser(String id) async {
    if (_users.remove(id) == null) {
      throw StateError('User with id $id not found');
    }
  }
}

class FakeUserRecordRepository implements UserRecordRepository {
  final _records = <String, UserRecord>{};

  bool failOnCreate = false;

  @override
  Future<UserRecord> createUserRecord({
    required String userId,
    required String passwordHash,
  }) async {
    if (failOnCreate) {
      throw StateError('cannot create record');
    }
    if (_records.containsKey(userId)) {
      throw StateError('UserRecord for user $userId already exists');
    }

    final record = UserRecord(userId: userId, passwordHash: passwordHash);
    _records[userId] = record;
    return record;
  }

  @override
  Future<UserRecord> getUserRecordById(String id) async {
    final record = _records[id];
    if (record == null) {
      throw StateError('UserRecord for user $id not found');
    }
    return record;
  }

  @override
  Future<UserRecord> getUserRecordByLogin(String login) async {
    throw UnimplementedError();
  }

  @override
  Future<UserRecord> updateUserRecord(UserRecord record) async {
    if (!_records.containsKey(record.userId)) {
      throw StateError('UserRecord for user ${record.userId} not found');
    }
    _records[record.userId] = record;
    return record;
  }

  @override
  Future<UserRecord> updatePasswordHash(String userId, String passwordHash) {
    return updateUserRecord(
      UserRecord(userId: userId, passwordHash: passwordHash),
    );
  }

  @override
  Future<void> deleteUserRecord(String userId) async {
    if (_records.remove(userId) == null) {
      throw StateError('UserRecord for user $userId not found');
    }
  }
}
