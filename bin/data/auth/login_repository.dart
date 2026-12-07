import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../models/user_db_model.dart';
import '../../db_connection.dart';
import '../../utils/error_handler.dart';
import '../../utils/jwt_provider.dart';
import '../../utils/password_hasher.dart';
import '../support/postgres_support.dart';
import '../repository_interface.dart';

class LoginRepository extends IRepository<DBConnection, LoginRequest> {
  LoginRepository(this.jwt);

  final JwtProvider jwt;
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required LoginRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async {
    final userRaw = await connection.users.findOne(where.eq('email', credentials.email));
    if (userRaw == null) {
      throw LoginException(); 
    }
    final user = UserDBMongo.fromJson(userRaw);
    if (await PasswordHasher.verify(credentials.password, user.password)) {
      return (true, jwt.issue(userId: user.id, roleId: user.roleId));
    }
    throw LoginException(); 
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required LoginRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      'SELECT id, password, role FROM users WHERE email = @email',
      {'email': credentials.email},
    );
    if (rows.isEmpty) {
      throw LoginException();
    }
    final user = rows.first.toColumnMap();
    if (!await PasswordHasher.verify(credentials.password, user['password'] as String)) {
      throw LoginException();
    }
    return (true, jwt.issue(userId: '${user['id']}', roleId: user['role']?.toString() ?? ''));
  }
}
