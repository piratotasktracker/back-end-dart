import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../support/postgres_support.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';

class DeleteProjectRepository extends IRepository<DBConnection, String>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required String credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    final result = await connection.projects.deleteOne(where.eq('_id', ObjectId.fromHexString(credentials)));
    if(result.isSuccess){
      return (true, json.encode(ApiMessage(result: 'Project deleted successfully', statusCode: 200).toJson()));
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
    final result = await connection.db.query('DELETE FROM projects WHERE id = @id', {'id': parseId(credentials)});
    if (result.affectedRows == 0) {
      throw NotFoundException('Project not found');
    }
    return (true, json.encode(ApiMessage(result: 'Project deleted successfully', statusCode: 200).toJson()));
  }
}
