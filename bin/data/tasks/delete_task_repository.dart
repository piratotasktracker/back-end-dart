import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/postgres_support.dart';

class DeleteTaskRepository extends IRepository<DBConnection, String> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final removed = await connection.tasks.findAndModify(
      query: where.eq('_id', ObjectId.fromHexString(credentials)),
      remove: true,
    );
    if (removed == null) {
      throw NotFoundException('Task not found');
    }
    final task = TaskDBMongo.fromJson(removed);
    await recordMongo(connection, [
      activityDocument(
        type: ActivityType.taskDeleted,
        projectId: task.projectId,
        actorId: params!.context['userId'] as String,
        taskId: task.id,
        details: {'taskName': task.name},
      ),
    ]);
    return (true, json.encode(ApiMessage(result: 'Task deleted successfully', statusCode: 200).toJson()));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required String credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final result = await connection.db.query(
      '''
      WITH d AS (
        DELETE FROM tasks WHERE id = @id RETURNING id, project_id, name
      ), events AS (
        INSERT INTO activities (project_id, task_id, actor_id, type, details)
        SELECT project_id, id, @actor::int, 'task_deleted', jsonb_build_object('taskName', name) FROM d
      )
      SELECT count(*) FROM d''',
      {'id': parseId(credentials), 'actor': parseId(params?.context['userId'] as String?)},
    );
    if (result.first[0] == 0) {
      throw NotFoundException('Task not found');
    }
    return (true, json.encode(ApiMessage(result: 'Task deleted successfully', statusCode: 200).toJson()));
  }
}
