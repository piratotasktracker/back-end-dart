import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';

class UpdateTaskRepository extends IRepository<DBConnection, TaskRequest> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required TaskRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final actorId = params!.context['userId'] as String;
    final id = params.params['id'] ?? '';
    var modifier = modify;
    credentials.mongoUpdate(DateTime.now().toIso8601String()).forEach((key, value) {
      modifier = modifier.set(key, value);
    });
    final previous = await connection.tasks.findAndModify(
      query: where.eq('_id', ObjectId.fromHexString(id)),
      update: modifier,
      returnNew: false,
    );
    if (previous == null) {
      throw NotFoundException('Task not found');
    }
    final old = TaskDBMongo.fromJson(previous);
    Map<String, dynamic> event(ActivityType type, Map<String, Object?> details) => activityDocument(
          type: type,
          projectId: credentials.projectId,
          actorId: actorId,
          taskId: id,
          details: {'taskName': credentials.name, ...details},
        );

    final fields = changedFields(
      {'name': old.name, 'description': old.description, 'projectId': old.projectId},
      {'name': credentials.name, 'description': credentials.description, 'projectId': credentials.projectId},
    );
    final events = [
      if (old.assigneeId != credentials.assigneeId) await _assigned(connection, old.assigneeId, credentials.assigneeId, event),
      if (old.status != credentials.status)
        event(ActivityType.taskStatusChanged, {'from': old.status, 'to': credentials.status}),
      if (fields.isNotEmpty) event(ActivityType.taskUpdated, {'fields': fields}),
    ];
    await recordMongo(connection, events);
    return (true, json.encode(ApiMessage(result: 'Task ${credentials.name} updated successfully', statusCode: 200).toJson()));
  }

  Future<Map<String, dynamic>> _assigned(
    MongoConnection connection,
    String? fromId,
    String? toId,
    Map<String, dynamic> Function(ActivityType, Map<String, Object?>) event,
  ) async {
    final users = await usersByIds(connection, [fromId, toId]);
    return event(ActivityType.taskAssigned, {
      'fromId': fromId,
      'from': users[fromId]?.fullName,
      'toId': toId,
      'to': users[toId]?.fullName,
    });
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required TaskRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    try {
      final result = await connection.db.query(
        '''
        WITH old AS (
          SELECT id, name, description, status, project_id, assignee_id FROM tasks WHERE id = @id FOR UPDATE
        ), upd AS (
          UPDATE tasks t SET name = @name, description = @description, status = @status,
            project_id = @projectId, assignee_id = @assigneeId, updated_at = now()
          FROM old WHERE t.id = old.id
          RETURNING t.id, t.name, t.description, t.status, t.project_id, t.assignee_id
        ), events AS (
          INSERT INTO activities (project_id, task_id, actor_id, type, details)
          SELECT upd.project_id, upd.id, @actor::int, 'task_assigned', jsonb_build_object(
            'taskName', upd.name, 'fromId', old.assignee_id::text, 'from', fu.full_name,
            'toId', upd.assignee_id::text, 'to', tu.full_name)
          FROM old JOIN upd ON true
          LEFT JOIN users fu ON fu.id = old.assignee_id
          LEFT JOIN users tu ON tu.id = upd.assignee_id
          WHERE old.assignee_id IS DISTINCT FROM upd.assignee_id
          UNION ALL
          SELECT upd.project_id, upd.id, @actor::int, 'task_status_changed',
            jsonb_build_object('taskName', upd.name, 'from', old.status, 'to', upd.status)
          FROM old JOIN upd ON true
          WHERE old.status IS DISTINCT FROM upd.status
          UNION ALL
          SELECT upd.project_id, upd.id, @actor::int, 'task_updated', jsonb_build_object('taskName', upd.name, 'fields',
            to_jsonb(array_remove(ARRAY[
              CASE WHEN old.name IS DISTINCT FROM upd.name THEN 'name' END,
              CASE WHEN COALESCE(old.description, '') <> COALESCE(upd.description, '') THEN 'description' END,
              CASE WHEN old.project_id <> upd.project_id THEN 'projectId' END
            ], NULL)))
          FROM old JOIN upd ON true
          WHERE old.name IS DISTINCT FROM upd.name
             OR COALESCE(old.description, '') <> COALESCE(upd.description, '')
             OR old.project_id <> upd.project_id
        )
        SELECT count(*) FROM upd''',
        {
          'id': parseId(params?.params['id']),
          'actor': parseId(params?.context['userId'] as String?),
          'name': credentials.name,
          'description': credentials.description,
          'status': credentials.status,
          'projectId': parseId(credentials.projectId),
          'assigneeId': parseOptionalId(credentials.assigneeId),
        },
      );
      if (result.first[0] == 0) {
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
