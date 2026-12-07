import 'package:shelf/shelf.dart';

import '../../data/projects/get_projects_repository.dart';
import '../../data/repository_interface.dart';
import '../../db_connection.dart';
import '../handler_interface.dart';
import '../../utils/permission_check_mixin.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

class GetProjects with PermissionCheckMixin implements IHandler{
  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async{
    final bool isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final result = await repository.interact(connection: connection, credentials: null, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  @override
  List<Permission> get permissionsList => [Permission.canGetProjects];

  @override
  IRepository<DBConnection, void> get repository => GetProjectsRepository();

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }

}
