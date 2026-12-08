import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../db_connection.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/comment_support.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';

/// Comments of a task, oldest first.
class GetCommentsRepository extends IRepository<DBConnection, void> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final task = await visibleTask(connection, params?.params['id'] ?? '', params?.context['userId'] as String?, all: isBypassed);
    final documents = await connection.comments.find(where.eq('taskId', task.id).sortBy('_id')).toList();
    final users = await usersByIds(connection, documents.map((document) => document['authorId'] as String?));
    return (true, json.encode([for (final document in documents) commentFromMongo(document, users).toJson()]));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    // One round trip: the visibility check yields a row even without comments.
    final rows = await connection.db.query(
      '''
      SELECT v.visible, f.*
      FROM (SELECT EXISTS (SELECT 1 FROM tasks t WHERE t.id = @taskId AND $taskVisibleTo) AS visible) v
      LEFT JOIN LATERAL (
        SELECT $commentColumns FROM comments c LEFT JOIN users u ON u.id = c.author_id
        WHERE c.task_id = @taskId ORDER BY c.id
      ) f ON v.visible''',
      {
        'taskId': parseId(params?.params['id']),
        'userId': parseId(params?.context['userId'] as String?),
        'all': isBypassed,
      },
    );
    if (rows.first.toColumnMap()['visible'] != true) {
      throw const NotFoundException('Task not found');
    }
    return (true, json.encode([
      for (final row in rows)
        if (row.toColumnMap() case final columns when columns['id'] != null) commentFromRow(columns).toJson(),
    ]));
  }
}
