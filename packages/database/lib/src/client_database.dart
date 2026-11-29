import "dart:io";

import "package:drift/drift.dart";
import "package:drift/native.dart";
import "package:models/models.dart";

import 'tables/tables.dart';
import "utils/json_converter.dart";

part "generated/client_database.g.dart";

@DriftDatabase(tables: [Users, Chats, ChatMembers, Messages])
class ClientDatabase extends _$ClientDatabase {
  ClientDatabase(super.executor);

  factory ClientDatabase.memory() => ClientDatabase(NativeDatabase.memory());
  factory ClientDatabase.file(String path) =>
      ClientDatabase(NativeDatabase.createInBackground(File(path)));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
  );
}
