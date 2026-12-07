import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../models/result_models.dart';
import '../../models/role_model.dart';
import '../support/postgres_support.dart';
import '../../utils/error_handler.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class CreateRoleRepository extends IRepository<DBConnection, RoleRequest> {

  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required RoleRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    final result = await connection.roles.insertOne(
      credentials.toJson()
    );
    if(result.isSuccess){
      return (true, json.encode(SuccessMessage(result: 'Role ${credentials.name} created successfully', statusCode: 200)));
    }else{
      throw FormatException(); 
    }
  }


  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required RoleRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final columns = RolePostgreModel.columnsFrom(credentials);
    try {
      await connection.db.query(
        'INSERT INTO roles (${columns.keys.join(', ')}) VALUES (${columns.keys.map((c) => '@$c').join(', ')})',
        columns,
      );
    } on ServerException catch (e) {
      if (e.code == PgCodes.uniqueViolation) {
        throw ConflictException('Role ${credentials.name} already exists');
      }
      rethrow;
    }
    return (true, json.encode(SuccessMessage(result: 'Role ${credentials.name} created successfully', statusCode: 200).toJson()));
  }
}
