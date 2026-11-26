import 'package:models/models.dart';
import 'package:database/server_database.dart';

class UserRepository {
  final ServerDatabase _db;
  UserRepository({required ServerDatabase database}) : _db = database;

  Future<User> getUserById(String id) async {
    return _db.managers.users.filter((f) => f.uuid.equals(id)).getSingle();
  }

  Future<User> getUserByLogin(String login) async {
    return _db.managers.users
        .filter((f) => f.userName.equals(login))
        .getSingle();
  }
}
