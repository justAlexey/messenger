import 'package:database/server_database.dart';
import 'package:database/src/utils/json_converter.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:models/server_models.dart';
import 'package:test/test.dart';

void main() {
  // ---------------------------------------------------------------------------
  // Чистая функция без базы: конвертер проверяем отдельно и быстро.
  // ---------------------------------------------------------------------------
  group('MapToJsonConverter', () {
    const converter = MapToJsonConverter();

    test('round-trips a flat map', () {
      const value = <String, Object?>{'type': 'text', 'text': 'привет'};

      expect(converter.fromSql(converter.toSql(value)), value);
    });

    test('round-trips nested values', () {
      const value = <String, Object?>{
        'type': 'image',
        'meta': <String, Object?>{'width': 1920, 'height': 1080},
        'tags': <Object?>['a', 'b'],
      };

      expect(converter.fromSql(converter.toSql(value)), value);
    });

    test('round-trips an empty map', () {
      const value = <String, Object?>{};

      expect(converter.fromSql(converter.toSql(value)), value);
    });
  });

  // ---------------------------------------------------------------------------
  // Схема: проверяем не schemaVersion, а то, что таблицы реально созданы.
  // Пустая выборка из каждой таблицы — самый честный smoke-тест.
  // ---------------------------------------------------------------------------
  group('ServerDatabase schema', () {
    late ServerDatabase db;

    setUp(() => db = ServerDatabase.memory());
    tearDown(() => db.close());

    test('creates all server tables on open', () async {
      expect(await db.managers.users.get(), isEmpty);
      expect(await db.managers.chats.get(), isEmpty);
      expect(await db.managers.chatMembers.get(), isEmpty);
      expect(await db.managers.messages.get(), isEmpty);
      expect(await db.managers.userRecords.get(), isEmpty);
    });

    test('creates tables before the first write', () async {
      // Регрессия: onCreate должен дождаться createAll(), иначе первый DELETE
      // на свежей базе прилетает раньше, чем таблицы созданы.
      final affected = await db.managers.users
          .filter((f) => f.uuid.equals('missing'))
          .delete();

      expect(affected, 0);
    });
  });

  group('Users table', () {
    late ServerDatabase db;

    setUp(() => db = ServerDatabase.memory());
    tearDown(() => db.close());

    test('stores and reads a user back', () async {
      final user = _user(uuid: 'u1', userName: 'alice', displayName: 'Alice');
      await _insertUser(db, user);

      final read = await _readUser(db, 'u1');

      expect(read, user);
    });

    test('keeps displayName null when it was not provided', () async {
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));

      final read = await _readUser(db, 'u1');

      expect(read.displayName, isNull);
    });

    test('rejects a duplicate userName', () async {
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));

      await expectLater(
        _insertUser(db, _user(uuid: 'u2', userName: 'alice')),
        throwsA(isA<Exception>()),
      );
    });

    test('rejects a duplicate uuid', () async {
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));

      await expectLater(
        _insertUser(db, _user(uuid: 'u1', userName: 'bob')),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('Chats table', () {
    late ServerDatabase db;

    setUp(() => db = ServerDatabase.memory());
    tearDown(() => db.close());

    test('stores a chat with a title', () async {
      final chat = _chat(uuid: 'c1', title: 'General');
      await _insertChat(db, chat);

      expect(await _readChat(db, 'c1'), chat);
    });

    test('keeps title null when it was not provided', () async {
      await _insertChat(db, _chat(uuid: 'c1'));

      expect((await _readChat(db, 'c1')).title, isNull);
    });
  });

  group('Messages table', () {
    late ServerDatabase db;

    setUp(() async {
      db = ServerDatabase.memory();
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));
      await _insertChat(db, _chat(uuid: 'c1'));
    });
    tearDown(() => db.close());

    test('stores message content through the JSON converter', () async {
      const content = <String, Object?>{'type': 'text', 'text': 'привет'};
      final message = _message(uuid: 'm1', content: content);
      await _insertMessage(db, message);

      final read = await _readMessage(db, 'm1');

      expect(read, message);
      expect(read.content, content);
    });

    test('returns messages ordered by createdAt', () async {
      await _insertMessage(
        db,
        _message(uuid: 'later', createdAt: DateTime.utc(2026, 1, 2)),
      );
      await _insertMessage(
        db,
        _message(uuid: 'earlier', createdAt: DateTime.utc(2026, 1, 1)),
      );

      final read = await (db.select(
        db.messages,
      )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();

      expect(read.map((m) => m.uuid), ['earlier', 'later']);
    });
  });

  group('ChatMembers table', () {
    late ServerDatabase db;

    setUp(() async {
      db = ServerDatabase.memory();
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));
      await _insertUser(db, _user(uuid: 'u2', userName: 'bob'));
      await _insertChat(db, _chat(uuid: 'c1'));
    });
    tearDown(() => db.close());

    test('stores a membership', () async {
      await _insertMember(db, chatId: 'c1', userId: 'u1');

      final read = await db.managers.chatMembers
          .filter(
            (f) => f.chatId.uuid.equals('c1') & f.userId.uuid.equals('u1'),
          )
          .getSingle();

      expect(read.chatId, 'c1');
      expect(read.userId, 'u1');
      expect(read.lastReadMessageId, isNull);
    });

    test('rejects a duplicate chat/user pair', () async {
      await _insertMember(db, chatId: 'c1', userId: 'u1');

      await expectLater(
        _insertMember(db, chatId: 'c1', userId: 'u1'),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('UserRecords table', () {
    late ServerDatabase db;

    setUp(() async {
      db = ServerDatabase.memory();
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));
    });
    tearDown(() => db.close());

    test('stores a password hash for a user', () async {
      await _insertUserRecord(db, userId: 'u1', passwordHash: 'hash');

      final read = await db.managers.userRecords
          .filter((f) => f.userId.uuid.equals('u1'))
          .getSingle();

      expect(read.passwordHash, 'hash');
    });

    test('rejects a second record for the same user', () async {
      await _insertUserRecord(db, userId: 'u1', passwordHash: 'hash-1');

      await expectLater(
        _insertUserRecord(db, userId: 'u1', passwordHash: 'hash-2'),
        throwsA(isA<Exception>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // Известная дыра: SQLite по умолчанию не проверяет внешние ключи.
  // Тесты написаны как контракт, но пока помечены skip.
  // Когда добавишь `PRAGMA foreign_keys = ON` в beforeOpen — сними skip.
  // ---------------------------------------------------------------------------
  group('Foreign keys', () {
    late ServerDatabase db;

    setUp(() => db = ServerDatabase.memory());
    tearDown(() => db.close());

    test('rejects a message with an unknown sender', () async {
      await expectLater(
        _insertMessage(db, _message(uuid: 'm1', senderId: 'ghost')),
        throwsA(isA<Exception>()),
      );
    }, skip: 'Foreign keys are not enforced yet (PRAGMA foreign_keys = ON)');

    test('cascades message deletion when a chat is deleted', () async {
      await _insertUser(db, _user(uuid: 'u1', userName: 'alice'));
      await _insertChat(db, _chat(uuid: 'c1'));
      await _insertMessage(db, _message(uuid: 'm1'));

      await (db.delete(db.chats)..where((t) => t.uuid.equals('c1'))).go();

      expect(await db.managers.messages.get(), isEmpty);
    }, skip: 'Foreign keys are not enforced yet (PRAGMA foreign_keys = ON)');
  });
}

// -----------------------------------------------------------------------------
// Фабрики и хелперы. Явные параметры вместо магии, фиксированные UTC-даты —
// чтобы тесты не зависели от таймзоны и порядка запуска.
// -----------------------------------------------------------------------------

User _user({
  required String uuid,
  required String userName,
  String? displayName,
}) => User(
  uuid: uuid,
  userName: userName,
  createdAt: DateTime.utc(2026, 1, 1),
  displayName: displayName,
);

Chat _chat({required String uuid, String? title}) =>
    Chat(uuid: uuid, createdAt: DateTime.utc(2026, 1, 1), title: title);

Message _message({
  required String uuid,
  String senderId = 'u1',
  String chatId = 'c1',
  Map<String, Object?> content = const {'type': 'text', 'text': 'hi'},
  DateTime? createdAt,
}) => Message(
  uuid: uuid,
  senderId: senderId,
  chatId: chatId,
  content: content,
  createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
);

Future<void> _insertUser(ServerDatabase db, User user) =>
    db.managers.users.create(
      (o) => UsersCompanion.insert(
        uuid: user.uuid,
        userName: user.userName,
        createdAt: user.createdAt,
        displayName: Value(user.displayName),
      ),
    );

Future<User> _readUser(ServerDatabase db, String uuid) =>
    db.managers.users.filter((f) => f.uuid.equals(uuid)).getSingle();

Future<void> _insertChat(ServerDatabase db, Chat chat) =>
    db.managers.chats.create(
      (o) => ChatsCompanion.insert(
        uuid: chat.uuid,
        createdAt: chat.createdAt,
        title: Value(chat.title),
      ),
    );

Future<Chat> _readChat(ServerDatabase db, String uuid) =>
    db.managers.chats.filter((f) => f.uuid.equals(uuid)).getSingle();

Future<void> _insertMessage(ServerDatabase db, Message message) =>
    db.managers.messages.create(
      (o) => MessagesCompanion.insert(
        uuid: message.uuid,
        senderId: message.senderId,
        chatId: message.chatId,
        content: message.content,
        createdAt: message.createdAt,
      ),
    );

Future<Message> _readMessage(ServerDatabase db, String uuid) =>
    db.managers.messages.filter((f) => f.uuid.equals(uuid)).getSingle();

Future<void> _insertMember(
  ServerDatabase db, {
  required String chatId,
  required String userId,
}) => db.managers.chatMembers.create(
  (o) => ChatMembersCompanion.insert(chatId: chatId, userId: userId),
);

Future<void> _insertUserRecord(
  ServerDatabase db, {
  required String userId,
  required String passwordHash,
}) => db.managers.userRecords.create(
  (o) =>
      UserRecordsCompanion.insert(userId: userId, passwordHash: passwordHash),
);
