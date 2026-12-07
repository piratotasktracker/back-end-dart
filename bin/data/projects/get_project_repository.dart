import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../db_connection.dart';
import '../../models/project_model.dart';
import '../../utils/error_handler.dart';
import '../support/mongo_support.dart';
import '../support/postgres_support.dart';
import '../repository_interface.dart';

class GetProjectRepository extends IRepository<DBConnection, void>{
  
  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection, 
    required void credentials, 
    Request? params,
    required bool isBypassed,
  }) async{
    if(params != null){
      final id = params.params['id'];
      final String? userId = params.context["userId"] as String?;
      final Map<String, dynamic>? projectRaw;
      if(isBypassed){
        projectRaw = await connection.projects.findOne(where
          .eq('_id', ObjectId.fromHexString(id??''))
        );
      }else{
        projectRaw = await connection.projects.findOne(where
          .eq('_id', ObjectId.fromHexString(id??''))
          .oneFrom('teamMembers', [userId])
        );
      }
      if (projectRaw == null) {
        throw NotFoundException();
      }
      final ProjectDBMongo project = ProjectDBMongo.fromJson(projectRaw);
      if (!isBypassed && !project.teamMembers.contains(userId)) {
        throw NotFoundException();
      }
      final users = await usersByIds(connection, project.teamMembers);
      final members = [for (final id in project.teamMembers) if (users[id] case final user?) user];
      return (true, json.encode(project.toProject(members).toJson()));
    }else{
      throw NotFoundException();
    }
  }
  

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      projectSelect('p.id = @id AND $projectVisibleTo'),
      {
        'id': parseId(params?.params['id']),
        'userId': parseId(params?.context['userId'] as String?),
        'all': isBypassed,
      },
    );
    if (rows.isEmpty) {
      throw NotFoundException();
    }
    return (true, json.encode(projectFromRow(rows.first.toColumnMap()).toJson()));
  }
}
