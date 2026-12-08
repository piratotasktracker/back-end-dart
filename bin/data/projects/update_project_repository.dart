import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/project_model.dart';
import '../../utils/error_handler.dart';
import '../repository_interface.dart';
import '../support/activity_support.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';

class UpdateProjectRepository extends IRepository<DBConnection, ProjectRequest> {
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required ProjectRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final actorId = params!.context['userId'] as String;
    final id = params.params['id'] ?? '';
    var modifier = modify;
    credentials.mongoUpdate(DateTime.now().toIso8601String()).forEach((key, value) {
      modifier = modifier.set(key, value);
    });
    final previous = await connection.projects.findAndModify(
      query: where.eq('_id', ObjectId.fromHexString(id)),
      update: modifier,
      returnNew: false,
    );
    if (previous == null) {
      throw NotFoundException('Project not found');
    }
    final old = ProjectDBMongo.fromJson(previous);
    final fields = changedFields(
      {'name': old.name, 'description': old.description},
      {'name': credentials.name, 'description': credentials.description},
    );
    final added = credentials.teamMembers.toSet().difference(old.teamMembers.toSet());
    final users = await usersByIds(connection, added);
    Map<String, dynamic> event(ActivityType type, Map<String, Object?> details) => activityDocument(
          type: type,
          projectId: id,
          actorId: actorId,
          details: {'projectName': credentials.name, ...details},
        );
    await recordMongo(connection, [
      if (fields.isNotEmpty) event(ActivityType.projectUpdated, {'fields': fields}),
      for (final memberId in added)
        event(ActivityType.projectMemberAdded, {'memberId': memberId, 'memberName': users[memberId]?.fullName}),
    ]);
    return (true, json.encode(ApiMessage(result: 'Project ${credentials.name} updated successfully', statusCode: 200).toJson()));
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
        WITH old AS (
          SELECT id, name, description FROM projects WHERE id = @id FOR UPDATE
        ), upd AS (
          UPDATE projects p SET name = @name, description = @description, updated_at = now()
          FROM old WHERE p.id = old.id
          RETURNING p.id, p.name, p.description
        ), removed AS (
          DELETE FROM project_team_members m USING upd
          WHERE m.project_id = upd.id AND m.user_id <> ALL(@members::int[])
        ), added AS (
          INSERT INTO project_team_members (project_id, user_id)
          SELECT upd.id, m FROM upd, (SELECT DISTINCT unnest(@members::int[]) AS m) ids
          ON CONFLICT DO NOTHING
          RETURNING project_id, user_id
        ), events AS (
          INSERT INTO activities (project_id, actor_id, type, details)
          SELECT upd.id, @actor::int, 'project_updated', jsonb_build_object('projectName', upd.name, 'fields',
            to_jsonb(array_remove(ARRAY[
              CASE WHEN old.name IS DISTINCT FROM upd.name THEN 'name' END,
              CASE WHEN COALESCE(old.description, '') <> COALESCE(upd.description, '') THEN 'description' END
            ], NULL)))
          FROM old JOIN upd ON true
          WHERE old.name IS DISTINCT FROM upd.name OR COALESCE(old.description, '') <> COALESCE(upd.description, '')
          UNION ALL
          SELECT upd.id, @actor::int, 'project_member_added',
            jsonb_build_object('projectName', upd.name, 'memberId', u.id::text, 'memberName', u.full_name)
          FROM upd JOIN added ON added.project_id = upd.id JOIN users u ON u.id = added.user_id
        )
        SELECT count(*) FROM upd''',
        {
          'id': parseId(params?.params['id']),
          'actor': parseId(params?.context['userId'] as String?),
          'name': credentials.name,
          'description': credentials.description,
          'members': credentials.teamMembers.map(parseId).toList(),
        },
      );
      if (result.first[0] == 0) {
        throw NotFoundException('Project not found');
      }
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw FormatException('Unknown team member');
      }
      rethrow;
    }
    return (true, json.encode(ApiMessage(result: 'Project ${credentials.name} updated successfully', statusCode: 200).toJson()));
  }
}
