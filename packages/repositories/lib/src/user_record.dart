import 'package:models/server_models.dart';
import 'package:database/server_database.dart';

class UserRecordRepository {
  final ServerDatabase _db;
  UserRecordRepository({required ServerDatabase database}) : _db = database;

  Future<UserRecord> getUserRecordById(String id) async {
    return _db.managers.userRecords
        .filter((f) => f.userId.uuid.equals(id))
        .getSingle();
  }

  Future<UserRecord> getUserRecordByLogin(String login) async {
    return _db.managers.userRecords
        .filter((f) => f.userId.userName.equals(login))
        .getSingle();
  }
}
