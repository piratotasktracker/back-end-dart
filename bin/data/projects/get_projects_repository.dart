import 'dart:convert';

import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../../db_connection.dart';
import '../../models/project_model.dart';
import '../support/postgres_support.dart';
import '../support/mongo_support.dart';
import '../repository_interface.dart';

class GetProjectsRepository extends IRepository<DBConnection, void>{
  

  @override
  Future<(bool, String)> interactMongo({
    required MongoConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final userId = params?.context['userId'] as String?;
    final raw = await connection.projects.find(isBypassed ? where : where.oneFrom('teamMembers', [userId])).toList();
    final projects = raw.map(ProjectDBMongo.fromJson).toList();
    final users = await usersByIds(connection, projects.expand((project) => project.teamMembers));
    return (true, json.encode([
      for (final project in projects)
        project.toProjectResponse([
          for (final id in project.teamMembers)
            if (users[id] case final user?) user,
        ]).toJson(),
    ]));
  }

  @override
  Future<(bool, String)> interactPostgre({
    required PostgreConnection connection,
    required void credentials,
    Request? params,
    required bool isBypassed,
  }) async {
    final rows = await connection.db.query(
      projectSelect(projectVisibleTo),
      {'userId': parseId(params?.context['userId'] as String?), 'all': isBypassed},
    );
    return (true, json.encode([for (final row in rows) projectFromRow(row.toColumnMap()).toJson()]));
  }
}
