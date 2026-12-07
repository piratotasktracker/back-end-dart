import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../utils/error_handler.dart';
import '../../utils/role_cache.dart';
import '../support/postgres_support.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class DeleteRoleRepository extends IRepository<DBConnection, String>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required String credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    final role = await connection.roles.findOne(where
      .eq('_id', ObjectId.fromHexString(credentials))
    );
    if(role == null){
      throw NotFoundException();
    }
    final result = await connection.roles.deleteOne(where.eq('_id', ObjectId.fromHexString(credentials)));
    
    if(result.isSuccess){
      RoleCache.instance.invalidate(credentials);
      return (true, json.encode(ApiMessage(result: 'Role deleted successfully', statusCode: 200).toJson()));
    }else{
      throw FormatException();
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final id = parseId(credentials);
    try {
      final result = await connection.db.query('DELETE FROM roles WHERE id = @id', {'id': id});
      if (result.affectedRows == 0) {
        throw NotFoundException('Role not found');
      }
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw ConflictException('Role is assigned to users');
      }
      rethrow;
    }
    RoleCache.instance.invalidate('$id');
    return (true, json.encode(ApiMessage(result: 'Role deleted successfully', statusCode: 200).toJson()));
  }
}
