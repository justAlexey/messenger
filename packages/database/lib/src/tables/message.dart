import "package:drift/drift.dart";
import "package:models/models.dart";

import "./user.dart";
import "../utils/json_converter.dart";
import './chat.dart';

@UseRowClass(Message)
class Messages extends Table {
  TextColumn get uuid => text()();
  TextColumn get senderId => text().references(Users, #uuid)();
  TextColumn get chatId =>
      text().references(Chats, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get content => text().map(const MapToJsonConverter())();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {uuid};
}
