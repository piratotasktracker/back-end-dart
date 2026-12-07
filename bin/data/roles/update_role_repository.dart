import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../db_connection.dart';
import '../../models/result_models.dart';
import '../../models/role_model.dart';
import '../../utils/role_cache.dart';
import '../support/postgres_support.dart';
import '../../utils/error_handler.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class UpdateRoleRepository extends IRepository<DBConnection, RoleRequest>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required RoleRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    if(params!=null){
      final id = params.params['id'];
      var modifier = modify;
      credentials.toJson().forEach((key, value) {
        modifier = modifier.set(key, value);
      });
      final result = await connection.roles.updateOne(
        where.eq('_id', ObjectId.fromHexString(id??'')),
        modifier,
      );
      if(result.isSuccess){
        RoleCache.instance.invalidate(id!);
        return (true, json.encode(SuccessMessage(result: 'Role ${credentials.name} updated successfully', statusCode: 200).toJson()));
      }else{
        throw FormatException();  
      }
    }else{
      throw Exception();
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required RoleRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final id = parseId(params?.params['id']);
    final columns = RolePostgreModel.columnsFrom(credentials);
    try {
      final result = await connection.db.query(
        'UPDATE roles SET ${columns.keys.map((c) => '$c = @$c').join(', ')} WHERE id = @id',
        {...columns, 'id': id},
      );
      if (result.affectedRows == 0) {
        throw NotFoundException('Role not found');
      }
    } on ServerException catch (e) {
      if (e.code == PgCodes.uniqueViolation) {
        throw ConflictException('Role ${credentials.name} already exists');
      }
      rethrow;
    }
    RoleCache.instance.invalidate('$id');
    return (true, json.encode(SuccessMessage(result: 'Role ${credentials.name} updated successfully', statusCode: 200).toJson()));
  }
}
