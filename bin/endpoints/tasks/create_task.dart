import 'package:shelf/shelf.dart';

import '../../utils/request_body.dart';
import '../../data/repository_interface.dart';
import '../../data/tasks/create_task_repository.dart';
import '../../models/task_model.dart';
import '../../db_connection.dart';
import '../../validators/trasks/task_validator.dart';
import '../../validators/validator_interface.dart';
import '../handler_interface.dart';
import '../../utils/permission_check_mixin.dart';
import '../../utils/permission_level.dart';

class CreateTask with PermissionCheckMixin implements IPostHandler{

  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async{
    final bool isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final credentials = await readJson(req, (body) => TaskRequest.fromJson({...body, 'createdById': req.context['userId']}));
    validator.validate(credentials);
    final result = await repository.interact(connection: connection, credentials: credentials, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  @override
  List<ActionPermission> get permissionsList => [ActionPermission.canCreateTasks];
  
  @override
  IValidator validator = TaskValidator();

  @override
  IRepository<DBConnection, TaskRequest> get repository => CreateTaskRepository();

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }

}