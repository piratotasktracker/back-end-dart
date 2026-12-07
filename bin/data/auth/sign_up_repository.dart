import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../models/role_model.dart';
import '../../models/sign_up_model.dart';
import '../../db_connection.dart';
import '../../utils/error_handler.dart';
import '../../utils/password_hasher.dart';
import '../support/postgres_support.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class SignUpRepository extends IRepository<DBConnection, SignUpModel>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required SignUpModel credentials,
    Request? params,
    required bool isBypassed,
  }) async{
    final existing = await connection.users.findOne(where.eq('email', credentials.email));
    if (existing != null) {
      throw UserExistsException();
    }
    final roleId = credentials.roleId;
    if (roleId != null) {
      final roleRaw = await connection.roles.findOne(where.eq('_id', ObjectId.fromHexString(roleId)));
      if (roleRaw == null) {
        throw FormatException('Unknown role');
      }
      if (RoleMongoModel.fromJson(roleRaw).isAdmin) {
        throw UnauthorizedException('Admin role can not be self-assigned');
      }
    }
    await connection.users.insertOne({
      "email": credentials.email,
      "password": await PasswordHasher.hash(credentials.password),
      "full_name": credentials.full_name,
      "avatar": credentials.avatar,
      "roleId": roleId
    });
    return (true, json.encode({"result": "success"}));
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required SignUpModel credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final roleId = parseOptionalId(credentials.roleId);
    if (roleId != null) {
      final role = await connection.db.query('SELECT is_admin FROM roles WHERE id = @id', {'id': roleId});
      if (role.isEmpty) {
        throw FormatException('Unknown role');
      }
      if (role.first[0] == true) {
        throw UnauthorizedException('Admin role can not be self-assigned');
      }
    }
    final hashedPassword = await PasswordHasher.hash(credentials.password);
    try {
      await connection.db.query(
        'INSERT INTO users (email, password, full_name, avatar, role) '
        'VALUES (@email, @password, @fullName, @avatar, @role)',
        {
          'email': credentials.email,
          'password': hashedPassword,
          'fullName': credentials.full_name ?? '',
          'avatar': credentials.avatar,
          'role': roleId,
        },
      );
    } on ServerException catch (e) {
      if (e.code == PgCodes.uniqueViolation) {
        throw UserExistsException();
      }
      rethrow;
    }
    return (true, json.encode({"result": "success"}));
  }
}
