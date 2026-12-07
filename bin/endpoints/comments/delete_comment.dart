import 'package:shelf/shelf.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../data/comments/delete_comment_repository.dart';
import '../../data/repository_interface.dart';
import '../../db_connection.dart';
import '../../utils/permission_check_mixin.dart';
import '../handler_interface.dart';

class DeleteComment with PermissionCheckMixin implements IHandler {
  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async {
    final isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final result = await repository.interact(connection: connection, credentials: null, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  @override
  List<Permission> get permissionsList => [Permission.canGetTasks];

  @override
  IRepository<DBConnection, void> get repository => DeleteCommentRepository();

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }
}
