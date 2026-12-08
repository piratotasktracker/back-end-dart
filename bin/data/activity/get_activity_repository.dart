import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';

class GetActivityRepository extends IRepository<DBConnection, ActivityPage> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required ActivityPage credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final userId = params?.context['userId'] as String?;
    final projectId = credentials.projectId;
    var selector = where;
    if (projectId != null) {
      var project = where.eq('_id', ObjectId.fromHexString(projectId));
      if (!isBypassed) {
        project = project.eq('teamMembers', userId);
      }
      if (await connection.projects.findOne(project.fields(['_id'])) == null) {
        throw NotFoundException('Project not found');
      }
      selector = selector.eq('projectId', projectId);
    } else if (!isBypassed) {
      final projects = await connection.projects.find(where.eq('teamMembers', userId).fields(['_id'])).toList();
      selector = selector.oneFrom('projectId', [for (final project in projects) (project['_id'] as ObjectId).oid]);
    }
    if (credentials.before case final before?) {
      selector = selector.lt('_id', ObjectId.fromHexString(before));
    }
    final documents =
        await connection.activities.find(selector.sortBy('_id', descending: true).limit(credentials.limit)).toList();
    final users = await usersByIds(connection, documents.map((document) => document['actorId'] as String?));
    return (true, json.encode([for (final document in documents) activityFromMongo(document, users).toJson()]));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required ActivityPage credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final parameters = {
      'userId': parseId(params?.context['userId'] as String?),
      'all': isBypassed,
      'before': credentials.before == null ? noCursor : parseId(credentials.before),
      'limit': credentials.limit,
    };
    final projectId = credentials.projectId;
    if (projectId == null) {
      final rows = await connection.db.query(
        activityRows('(@all::boolean OR a.project_id IN (SELECT project_id FROM project_team_members WHERE user_id = @userId))'),
        parameters,
      );
      return (true, json.encode([for (final row in rows) activityFromRow(row.toColumnMap()).toJson()]));
    }
    // One round trip: the visibility check yields a row even when the feed is empty.
    final rows = await connection.db.query(
      '''
      SELECT v.visible, f.*
      FROM (SELECT EXISTS (SELECT 1 FROM projects p WHERE p.id = @projectId AND $projectVisibleTo) AS visible) v
      LEFT JOIN LATERAL (${activityRows('a.project_id = @projectId')}) f ON v.visible''',
      {...parameters, 'projectId': parseId(projectId)},
    );
    if (rows.first.toColumnMap()['visible'] != true) {
      throw NotFoundException('Project not found');
    }
    return (true, json.encode([
      for (final row in rows)
        if (row.toColumnMap() case final columns when columns['id'] != null) activityFromRow(columns).toJson(),
    ]));
  }
}
