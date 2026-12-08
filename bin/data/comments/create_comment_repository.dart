import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/comment_support.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';

class CreateCommentRepository extends IRepository<DBConnection, CommentRequest> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required CommentRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final userId = params!.context['userId'] as String;
    final task = await visibleTask(connection, params.params['id'] ?? '', userId, all: isBypassed);
    final document = {
      '_id': ObjectId(),
      'taskId': task.id,
      'authorId': userId,
      'text': credentials.text,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    await connection.comments.insertOne(document);
    final id = (document['_id'] as ObjectId).oid;
    await recordMongo(connection, [
      activityDocument(
        type: ActivityType.commentAdded,
        projectId: task.projectId,
        actorId: userId,
        taskId: task.id,
        details: {'taskName': task.name, 'commentId': id, 'text': credentials.text},
      ),
    ]);
    final users = await usersByIds(connection, [userId]);
    return (true, json.encode(commentFromMongo(document, users).toJson()));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required CommentRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      '''
      WITH t AS (
        SELECT t.id, t.name, t.project_id FROM tasks t WHERE t.id = @taskId AND $taskVisibleTo
      ), c AS (
        INSERT INTO comments (task_id, author_id, text) SELECT id, @userId, @text FROM t
        RETURNING id, task_id, author_id, text, created_at
      ), events AS (
        INSERT INTO activities (project_id, task_id, actor_id, type, details)
        SELECT t.project_id, t.id, @userId, 'comment_added',
          jsonb_build_object('taskName', t.name, 'commentId', c.id::text, 'text', c.text)
        FROM t JOIN c ON true
      )
      SELECT $commentColumns FROM c LEFT JOIN users u ON u.id = c.author_id''',
      {
        'taskId': parseId(params?.params['id']),
        'userId': parseId(params?.context['userId'] as String?),
        'all': isBypassed,
        'text': credentials.text,
      },
    );
    if (rows.isEmpty) {
      throw const NotFoundException('Task not found');
    }
    return (true, json.encode(commentFromRow(rows.first.toColumnMap()).toJson()));
  }
}
