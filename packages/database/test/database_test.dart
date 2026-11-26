import 'package:database/server_database.dart';
import 'package:test/test.dart';
import 'package:models/server_models.dart';
import 'package:drift/drift.dart';

void main() {
  group("Test database create", () {
    late ServerDatabase database;

    setUp(() async {
      database = ServerDatabase.memory();
    });

    tearDown(() async {
      database.close();
    });

    test("Check database table", () async {
      expect(database.schemaVersion, 1);
    });
  });

  group("Test database tables", () {
    late ServerDatabase database;
    setUp(() {
      database = ServerDatabase.memory();
    });
    tearDown(() {
      database.close();
    });

    test("Test users table", () async {
      final String userName = "testUserName";
      final String displayName = "testDisplayName";
      final User user = User.create(
        userName: userName,
        displayName: displayName,
      );

      await database.managers.users.create(
        (o) => UsersCompanion.insert(
          uuid: user.uuid,
          userName: user.userName,
          createdAt: user.createdAt,
          displayName: Value(user.displayName),
        ),
      );

      final User readUser = await database.managers.users
          .filter((f) => f.uuid.equals(user.uuid))
          .getSingle();

      expect(user, readUser);
    });
  });
}
