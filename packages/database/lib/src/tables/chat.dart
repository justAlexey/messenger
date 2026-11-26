import "package:drift/drift.dart";
import "package:models/models.dart";

import "./user.dart";
import "./message.dart";

@UseRowClass(ChatMember)
class ChatMembers extends Table {
  TextColumn get chatId => text().references(Chats, #uuid)();
  TextColumn get userId => text().references(Users, #uuid)();
  TextColumn get lastReadMessageId =>
      text().nullable().references(Messages, #uuid)();

  @override
  Set<Column> get primaryKey => {chatId, userId};
}

@UseRowClass(Chat)
class Chats extends Table {
  TextColumn get uuid => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get title => text().nullable()();

  @override
  Set<Column> get primaryKey => {uuid};
}
