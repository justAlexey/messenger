import "package:drift/drift.dart";
import "package:models/server_models.dart";

@UseRowClass(User)
class Users extends Table {
  TextColumn get uuid => text()();
  TextColumn get userName => text().unique()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get displayName => text().nullable()();

  @override
  Set<Column> get primaryKey => {uuid};
}

@UseRowClass(UserRecord)
class UserRecords extends Table {
  TextColumn get userId =>
      text().references(Users, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get passwordHash => text()();

  @override
  Set<Column> get primaryKey => {userId};
}
