import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../db_connection.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../models/task_model.dart';
import '../../utils/error_handler.dart';
import '../support/postgres_support.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class UpdateTaskRepository extends IRepository<DBConnection, TaskRequest>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required TaskRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    if(params != null){
      String now = DateTime.now().toIso8601String();
      var modifier = modify;
      final id = params.params['id'];
      credentials.mongoUpdate(now).forEach((key, value) {
        modifier = modifier.set(key, value);
      });
      final result = await connection.tasks.updateOne(
        where.eq('_id', ObjectId.fromHexString(id??'')),
        modifier,
      );
      if (result.nMatched == 0) {
        throw NotFoundException('Task not found');
      }
      return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} updated successfully', statusCode: 200).toJson()));
    } else{
      throw Exception();
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required TaskRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final id = parseId(params?.params['id']);
    try {
      final result = await connection.db.query(
        'UPDATE tasks SET name = @name, description = @description, status = @status, '
        'project_id = @projectId, assignee_id = @assigneeId, updated_at = now() WHERE id = @id',
        {
          'id': id,
          'name': credentials.name,
          'description': credentials.description,
          'status': credentials.status,
          'projectId': parseId(credentials.projectId),
          'assigneeId': parseOptionalId(credentials.assigneeId),
        },
      );
      if (result.affectedRows == 0) {
        throw NotFoundException('Task not found');
      }
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw FormatException('Unknown project or assignee');
      }
      rethrow;
    }
    return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} updated successfully', statusCode: 200).toJson()));
  }
}
