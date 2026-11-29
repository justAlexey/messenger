import "dart:io";

import "package:drift/drift.dart";
import "package:drift/native.dart";
import "package:models/server_models.dart";

import 'tables/tables.dart';
import "utils/json_converter.dart";

part "generated/server_database.g.dart";

@DriftDatabase(tables: [Users, Chats, ChatMembers, Messages, UserRecords])
class ServerDatabase extends _$ServerDatabase {
  ServerDatabase(super.executor);

  factory ServerDatabase.memory() => ServerDatabase(NativeDatabase.memory());
  factory ServerDatabase.file(String path) =>
      ServerDatabase(NativeDatabase.createInBackground(File(path)));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
  );
}
