import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../../utils/error_handler.dart';
import '../support/postgres_support.dart';
import '../support/mongo_support.dart';
import '../repository_interface.dart';

class GetTaskRepository extends IRepository<DBConnection, String>{
  

  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final taskRaw = await connection.tasks.findOne(where.eq('_id', ObjectId.fromHexString(credentials)));
    if (taskRaw == null) {
      throw NotFoundException();
    }
    final task = TaskDBMongo.fromJson(taskRaw);
    final userId = params?.context['userId'] as String?;
    if (!isBypassed && task.createdById != userId && task.assigneeId != userId) {
      final project = await connection.projects.findOne(where
          .eq('_id', ObjectId.fromHexString(task.projectId))
          .oneFrom('teamMembers', [userId]));
      if (project == null) {
        throw NotFoundException();
      }
    }
    final linkedTasksRaw = task.linkedTasks.isEmpty
        ? const <Map<String, dynamic>>[]
        : await connection.tasks.find(where.oneFrom('_id', task.linkedTasks.map(ObjectId.fromHexString).toList())).toList();
    final users = await usersByIds(connection, [task.createdById, task.assigneeId]);
    final response = task.toTaskResponse(
      newLinkedTasks: linkedTasksRaw.map(_childFromMongo).toList(),
      createdBy: users[task.createdById] ?? missingUser(task.createdById),
      assignee: task.assigneeId == null ? null : users[task.assigneeId] ?? missingUser(task.assigneeId!),
    );
    return (true, json.encode(response.toJson()));
  }

  ChildTaskResponse _childFromMongo(Map<String, dynamic> raw) {
    final task = TaskDBMongo.fromJson(raw);
    return ChildTaskResponse(
      id: task.id,
      name: task.name,
      description: task.description,
      status: task.status,
      projectId: task.projectId,
      createdById: task.createdById,
      assigneeId: task.assigneeId,
      createdAt: task.createdAt,
      updatedAt: task.updatedAt,
    );
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final id = parseId(credentials);
    final rows = await connection.db.query(
      '$taskSelect WHERE t.id = @id AND $taskVisibleTo',
      {'id': id, 'userId': parseId(params?.context['userId'] as String?), 'all': isBypassed},
    );
    if (rows.isEmpty) {
      throw NotFoundException('Task not found');
    }
    final linked = await connection.db.query(
      'SELECT t.* FROM task_linked_tasks l JOIN tasks t ON t.id = l.linked_task_id WHERE l.task_id = @id ORDER BY t.id',
      {'id': id},
    );
    final task = taskFromRow(
      rows.first.toColumnMap(),
      linkedTasks: [for (final row in linked) childTaskFromRow(row.toColumnMap())],
    );
    return (true, json.encode(task.toJson()));
  }
}
