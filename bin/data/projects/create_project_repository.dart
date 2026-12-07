import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../models/project_model.dart';
import '../../db_connection.dart';
import '../../models/result_models.dart';
import '../support/postgres_support.dart';
import 'package:postgres/postgres.dart';
import '../repository_interface.dart';

class CreateProjectRepository extends IRepository<DBConnection, ProjectRequest>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required ProjectRequest credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    String now = DateTime.now().toIso8601String();
    final result = await connection.projects.insertOne(
      credentials.dbCreate(createdAt: now, updatedAt: now)
    );
    if(result.isSuccess){
      return (true, json.encode(SuccessMessage(result: 'Project ${credentials.name} created successfully', statusCode: 200)));
    }else{
      throw FormatException(); 
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required ProjectRequest credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final members = credentials.teamMembers.map(parseId).toList();
    try {
      final projectId = await connection.db.runTx((tx) async {
        final inserted = await tx.query(
          'INSERT INTO projects (name, description) VALUES (@name, @description) RETURNING id',
          {'name': credentials.name, 'description': credentials.description},
        );
        final id = inserted.first[0] as int;
        if (members.isNotEmpty) {
          await tx.query(
            'INSERT INTO project_team_members (project_id, user_id) SELECT @projectId, unnest(@members::int[])',
            {'projectId': id, 'members': members},
          );
        }
        return id;
      });
      return (true, json.encode(SuccessMessage(
        result: 'Project ${credentials.name} created successfully with ID: $projectId',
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
