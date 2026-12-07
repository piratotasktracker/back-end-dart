import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../models/user_db_model.dart';
import '../../utils/error_handler.dart';
import '../support/postgres_support.dart';
import '../repository_interface.dart';

class GetUserRepository extends IRepository<DBConnection, String>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required String credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    if(credentials.length<24){
      throw FormatException();
    }
    final userRaw = await connection.users.findOne(where.eq('_id', ObjectId.fromHexString(credentials)));
    if (userRaw == null) {
      throw NotFoundException();
    }
    final user = UserDBMongo.fromJson(userRaw);
    return (true, json.encode(user.toUserResponse().toJson()));
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      'SELECT ${userColumns('u')} FROM users u WHERE u.id = @id',
      {'id': parseId(credentials)},
    );
    if (rows.isEmpty) {
      throw NotFoundException('User not found');
    }
    return (true, json.encode(userFromRow(rows.first.toColumnMap()).toJson()));
  }
}
