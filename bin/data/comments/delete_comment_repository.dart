import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/postgres_support.dart';

/// Deletes a comment and its feed entry. Only the author or an admin may.
class DeleteCommentRepository extends IRepository<DBConnection, void> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final taskId = params?.params['id'] ?? '';
    final commentId = params?.params['commentId'] ?? '';
    final comment = await connection.comments.findOne(
      where.eq('_id', ObjectId.fromHexString(commentId)).eq('taskId', taskId),
    );
    if (comment == null) {
      throw const NotFoundException('Comment not found');
    }
    if (!isBypassed && comment['authorId'] != params?.context['userId']) {
      throw const UnauthorizedException('Only the author can delete a comment');
    }
    await connection.comments.deleteOne(where.eq('_id', comment['_id']));
    final task = await connection.tasks.findOne(where.eq('_id', ObjectId.fromHexString(taskId)));
    if (task != null) {
      await connection.activities.deleteOne(where
          .eq('projectId', TaskDBMongo.fromJson(task).projectId)
          .eq('type', ActivityType.commentAdded.wire)
          .eq('details.commentId', commentId));
    }
    return (true, json.encode(const ApiMessage(result: 'Comment deleted successfully', statusCode: 200).toJson()));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      '''
      WITH c AS (
        SELECT c.id, c.author_id, t.project_id
        FROM comments c JOIN tasks t ON t.id = c.task_id
        WHERE c.id = @id AND c.task_id = @taskId
      ), d AS (
        DELETE FROM comments x USING c
        WHERE x.id = c.id AND (@all::boolean OR c.author_id = @userId)
        RETURNING x.id
      ), events AS (
        DELETE FROM activities a USING c, d
        WHERE a.project_id = c.project_id AND a.task_id = @taskId
          AND a.type = 'comment_added' AND a.details->>'commentId' = d.id::text
      )
      SELECT (SELECT count(*) FROM c) AS found, (SELECT count(*) FROM d) AS deleted''',
      {
        'id': parseId(params?.params['commentId']),
        'taskId': parseId(params?.params['id']),
        'userId': parseId(params?.context['userId'] as String?),
        'all': isBypassed,
      },
    );
    final result = rows.first.toColumnMap();
    if (result['found'] == 0) {
      throw const NotFoundException('Comment not found');
    }
    if (result['deleted'] == 0) {
      throw const UnauthorizedException('Only the author can delete a comment');
    }
    return (true, json.encode(const ApiMessage(result: 'Comment deleted successfully', statusCode: 200).toJson()));
  }
}
