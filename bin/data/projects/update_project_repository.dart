import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../models/project_model.dart';
import '../../db_connection.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../utils/error_handler.dart';
import '../support/postgres_support.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class UpdateProjectRepository extends IRepository<DBConnection, ProjectRequest>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required ProjectRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    if(params!=null){
      final String now = DateTime.now().toIso8601String();
      var modifier = modify;
      final id = params.params['id'];
      credentials.mongoUpdate(now).forEach((key, value) {
        modifier = modifier.set(key, value);
      });
      final result = await connection.projects.updateOne(
        where.eq('_id', ObjectId.fromHexString(id??'')),
        modifier,
      );
      if(result.isSuccess){
        return (true, json.encode(ApiMessage(result: 'Project ${credentials.name} updated successfully', statusCode: 200).toJson()));
      }else{
        throw FormatException();  
      }
    }else{
      throw Exception();
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required ProjectRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final id = parseId(params?.params['id']);
    final members = credentials.teamMembers.map(parseId).toList();
    try {
      await connection.db.runTx((tx) async {
        final updated = await tx.query(
          'UPDATE projects SET name = @name, description = @description, updated_at = now() WHERE id = @id',
          {'id': id, 'name': credentials.name, 'description': credentials.description},
        );
        if (updated.affectedRows == 0) {
          throw NotFoundException('Project not found');
        }
        await tx.query('DELETE FROM project_team_members WHERE project_id = @id', {'id': id});
        if (members.isNotEmpty) {
          await tx.query(
            'INSERT INTO project_team_members (project_id, user_id) SELECT @id, unnest(@members::int[])',
            {'id': id, 'members': members},
          );
        }
      });
    } on ServerException catch (e) {
      if (e.code == PgCodes.foreignKeyViolation) {
        throw FormatException('Unknown team member');
      }
      rethrow;
    }
    return (true, json.encode(ApiMessage(result: 'Project ${credentials.name} updated successfully', statusCode: 200).toJson()));
  }
}
