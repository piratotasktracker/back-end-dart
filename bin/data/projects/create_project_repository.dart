import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/project_model.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/postgres_support.dart';

class CreateProjectRepository extends IRepository<DBConnection, ProjectRequest> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required ProjectRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final id = ObjectId();
    await connection.projects.insertOne({'_id': id, ...credentials.mongoCreate(DateTime.now().toIso8601String())});
    await recordMongo(connection, [
      activityDocument(
        type: ActivityType.projectCreated,
        projectId: id.oid,
        actorId: params!.context['userId'] as String,
        details: {'projectName': credentials.name},
      ),
    ]);
    return (true, json.encode(ApiMessage(result: 'Project ${credentials.name} created successfully with ID: ${id.oid}', statusCode: 200).toJson()));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required ProjectRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    try {
      final result = await connection.db.query(
        '''
        WITH p AS (
          INSERT INTO projects (name, description) VALUES (@name, @description) RETURNING id, name
        ), members AS (
          INSERT INTO project_team_members (project_id, user_id)
          SELECT p.id, m FROM p, (SELECT DISTINCT unnest(@members::int[]) AS m) ids
        ), events AS (
          INSERT INTO activities (project_id, actor_id, type, details)
          SELECT id, @actor::int, 'project_created', jsonb_build_object('projectName', name) FROM p
        )
        SELECT id FROM p''',
        {
          'name': credentials.name,
          'description': credentials.description,
          'members': credentials.teamMembers.map(parseId).toList(),
          'actor': parseId(params?.context['userId'] as String?),
        },
      );
      return (true, json.encode(ApiMessage(
        result: 'Project ${credentials.name} created successfully with ID: ${result.first[0]}',
        statusCode: 200,
      ).toJson()));
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw FormatException('Unknown team member');
      }
      rethrow;
    }
  }
}
