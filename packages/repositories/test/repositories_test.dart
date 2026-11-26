import 'package:models/models.dart';
import 'package:repositories/repositories.dart';
import 'package:test/test.dart';
import 'package:database/server_database.dart';
import 'package:drift/drift.dart';

void main() {
  group('Test UserRepository', () {
    late ServerDatabase database;
    late UserRepository repository;
    setUp(() async {
      database = ServerDatabase.memory();
      repository = UserRepository(database: database);
    });
    tearDown(() async {
      database.close();
    });

    test('Test getUserById', () async {
      final String userName = "testUserName";
      final String displayName = "testDisplayName";
      final User testUser = User.create(
        userName: userName,
        displayName: displayName,
      );
      await database.managers.users.create(
        (o) => UsersCompanion.insert(
          uuid: testUser.uuid,
          userName: testUser.userName,
          createdAt: testUser.createdAt,
          displayName: Value(testUser.displayName),
        ),
      );

      final User userFromDatabase = await repository.getUserById(testUser.uuid);
      expect(userFromDatabase, testUser);
    });
  });
}
