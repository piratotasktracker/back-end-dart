import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../models/login_model.dart';
import '../../models/user_db_model.dart';
import '../../db_connection.dart';
import '../../utils/error_handler.dart';
import '../../utils/jwt_provider.dart';
import '../../utils/password_hasher.dart';
import '../repository_interface.dart';

class LoginRepository extends IRepository<DBConnection, LoginModel> {
  LoginRepository(this.jwt);

  final JwtProvider jwt;
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required LoginModel credentials, 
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
    required LoginModel credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final result = await connection.db.query(
      '''
      SELECT row_to_json(u) AS user_data
      FROM (
        SELECT id, email, password, role, avatar, password, full_name
        FROM users
        WHERE email = @email
      ) u
      ''',
      substitutionValues: {
        'email': credentials.email,
      },
    );

    if (result.isEmpty) {
      throw LoginException(); 
    }

    final Map<String, dynamic> userJson = result.first[0] as Map<String, dynamic>;
    final user = UserDBPostgre.fromJson(userJson);

    if (await PasswordHasher.verify(credentials.password, user.password!)) {
      return (true, jwt.issue(userId: user.id.toString(), roleId: user.roleId));
    }

    throw LoginException();
  }

}