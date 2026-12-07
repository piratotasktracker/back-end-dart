import 'package:shelf/shelf.dart';

import '../../data/repository_interface.dart';
import '../../data/tasks/get_my_tasks_repository.dart';
import '../../db_connection.dart';
import '../handler_interface.dart';
import '../../utils/permission_check_mixin.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

class GetMyTasks with PermissionCheckMixin implements IHandler{
  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async{
    final bool isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final result = await repository.interact(connection: connection, credentials: null, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  @override
  List<Permission> get permissionsList => [];

  @override
  IRepository<DBConnection, void> get repository => GetMyTasksRepository();

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }

}
