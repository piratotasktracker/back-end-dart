import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../../utils/error_handler.dart';
import '../support/postgres_support.dart';
import '../support/mongo_support.dart';
import '../repository_interface.dart';

class GetTasksByProjectIdRepository extends IRepository<DBConnection, String>{
  

  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    if (!isBypassed) {
      final project = await connection.projects.findOne(where
          .eq('_id', ObjectId.fromHexString(credentials))
          .oneFrom('teamMembers', [params?.context['userId']]));
      if (project == null) {
        throw NotFoundException();
      }
    }
    final raw = await connection.tasks.find(where.eq('projectId', credentials)).toList();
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
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final projectId = parseId(credentials);
    if (!isBypassed) {
      final membership = await connection.db.query(
        'SELECT 1 FROM project_team_members WHERE project_id = @projectId AND user_id = @userId',
        {'projectId': projectId, 'userId': parseId(params?.context['userId'] as String?)},
      );
      if (membership.isEmpty) {
        throw NotFoundException();
      }
    }
    final rows = await connection.db.query(
      '$taskSelect WHERE t.project_id = @projectId ORDER BY t.id',
      {'projectId': projectId},
    );
    return (true, json.encode([for (final row in rows) taskFromRow(row.toColumnMap()).toJson()]));
  }
}
