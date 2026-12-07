import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../support/postgres_support.dart';
import '../support/mongo_support.dart';
import '../repository_interface.dart';

class GetMyTasksRepository extends IRepository<DBConnection, void>{
  

  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final userId = params?.context['userId'] as String?;
    final raw = await connection.tasks.find(where.eq('assigneeId', userId).or(where.eq('createdById', userId))).toList();
    return (true, json.encode(await _toResponses(connection, raw)));
  }

  Future<List<Map<String, dynamic>>> _toResponses(MongoConnection connection, List<Map<String, dynamic>> raw) async {
    final tasks = raw.map(TaskDBMongo.fromJson).toList();
    final users = await usersByIds(connection, tasks.expand((task) => [task.createdById, task.assigneeId]));
    return [
      for (final task in tasks)
        task.toTaskResponse(
          newLinkedTasks: [],
          createdBy: users[task.createdById] ?? missingUser(task.createdById),
          assignee: task.assigneeId == null ? null : users[task.assigneeId] ?? missingUser(task.assigneeId!),
        ).toJson(),
    ];
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      '$taskSelect WHERE t.assignee_id = @userId OR t.created_by_id = @userId ORDER BY t.id',
      {'userId': parseId(params?.context['userId'] as String?)},
    );
    return (true, json.encode([for (final row in rows) taskFromRow(row.toColumnMap()).toJson()]));
  }
}
