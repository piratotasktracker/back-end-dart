import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../models/task_model.dart';
import '../support/postgres_support.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class CreateTaskRepository extends IRepository<DBConnection, TaskRequest>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required TaskRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    String now = DateTime.now().toIso8601String();
    final result = await connection.tasks.insertOne(
      credentials.mongoCreate(createdById: params!.context['userId'] as String, now: now)
    );
    if(result.isSuccess){
      return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} created successfully', statusCode: 200)));
    }else{
      throw FormatException();
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required TaskRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final linkedTasks = credentials.linkedTasks.map(parseId).toList();
    try {
      await connection.db.runTx((tx) async {
        final inserted = await tx.query(
          'INSERT INTO tasks (name, description, status, project_id, created_by_id, assignee_id) '
          'VALUES (@name, @description, @status, @projectId, @createdById, @assigneeId) RETURNING id',
          {
            'name': credentials.name,
            'description': credentials.description,
            'status': credentials.status,
            'projectId': parseId(credentials.projectId),
            'createdById': parseId(params?.context['userId'] as String?),
            'assigneeId': parseOptionalId(credentials.assigneeId),
          },
        );
        if (linkedTasks.isNotEmpty) {
          await tx.query(
            'INSERT INTO task_linked_tasks (task_id, linked_task_id) SELECT @taskId, unnest(@linked::int[])',
            {'taskId': inserted.first[0], 'linked': linkedTasks},
          );
        }
      });
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw FormatException('Unknown project, assignee or linked task');
      }
      rethrow;
    }
    return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} created successfully', statusCode: 200).toJson()));
  }
}
