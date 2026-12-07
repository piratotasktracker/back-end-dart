import 'package:shelf/shelf.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../data/comments/create_comment_repository.dart';
import '../../data/repository_interface.dart';
import '../../db_connection.dart';
import '../../utils/permission_check_mixin.dart';
import '../../utils/request_body.dart';
import '../../validators/comments/comment_validator.dart';
import '../../validators/validator_interface.dart';
import '../handler_interface.dart';

/// Anyone who can see a task may comment on it.
class CreateComment with PermissionCheckMixin implements IPostHandler {
  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async {
    final isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final credentials = await readJson(req, CommentRequest.fromJson);
    validator.validate(credentials);
    final result = await repository.interact(connection: connection, credentials: credentials, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  @override
  List<Permission> get permissionsList => [Permission.canGetTasks];

  @override
  IValidator validator = CommentValidator();

  @override
  IRepository<DBConnection, CommentRequest> get repository => CreateCommentRepository();

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }
}
