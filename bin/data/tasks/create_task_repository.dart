import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';

class CreateTaskRepository extends IRepository<DBConnection, TaskRequest> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required TaskRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final actorId = params!.context['userId'] as String;
    final id = ObjectId();
    await connection.tasks.insertOne({
      '_id': id,
      ...credentials.mongoCreate(createdById: actorId, now: DateTime.now().toIso8601String()),
    });
    final assigneeId = credentials.assigneeId;
    final assignee = assigneeId == null ? null : (await usersByIds(connection, [assigneeId]))[assigneeId];
    await recordMongo(connection, [
      activityDocument(
        type: ActivityType.taskCreated,
        projectId: credentials.projectId,
        actorId: actorId,
        taskId: id.oid,
        details: {'taskName': credentials.name},
      ),
      if (assigneeId != null)
        activityDocument(
          type: ActivityType.taskAssigned,
          projectId: credentials.projectId,
          actorId: actorId,
          taskId: id.oid,
          details: {'taskName': credentials.name, 'fromId': null, 'from': null, 'toId': assigneeId, 'to': assignee?.fullName},
        ),
    ]);
    return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} created successfully', statusCode: 200).toJson()));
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
      await connection.db.query(
        '''
        WITH t AS (
          INSERT INTO tasks (name, description, status, project_id, created_by_id, assignee_id)
          VALUES (@name, @description, @status, @projectId, @actor, @assigneeId)
          RETURNING id, name, project_id, assignee_id
        ), linked AS (
          INSERT INTO task_linked_tasks (task_id, linked_task_id)
          SELECT t.id, unnest(@linked::int[]) FROM t
        ), events AS (
          INSERT INTO activities (project_id, task_id, actor_id, type, details)
          SELECT t.project_id, t.id, @actor::int, 'task_created', jsonb_build_object('taskName', t.name) FROM t
          UNION ALL
          SELECT t.project_id, t.id, @actor::int, 'task_assigned', jsonb_build_object(
            'taskName', t.name, 'fromId', NULL, 'from', NULL, 'toId', t.assignee_id::text, 'to', u.full_name)
          FROM t JOIN users u ON u.id = t.assignee_id
        )
        SELECT id FROM t''',
        {
          'name': credentials.name,
          'description': credentials.description,
          'status': credentials.status,
          'projectId': parseId(credentials.projectId),
          'actor': parseId(params?.context['userId'] as String?),
          'assigneeId': parseOptionalId(credentials.assigneeId),
          'linked': linkedTasks,
        },
      );
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw FormatException('Unknown project, assignee or linked task');
      }
      rethrow;
    }
    return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} created successfully', statusCode: 200).toJson()));
  }
}
