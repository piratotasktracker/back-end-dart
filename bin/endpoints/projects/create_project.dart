import 'package:shelf/shelf.dart';

import '../../utils/request_body.dart';
import '../../data/projects/create_project_repository.dart';
import '../../data/repository_interface.dart';
import '../../models/project_model.dart';
import '../../db_connection.dart';
import '../../validators/projects/project_validator.dart';
import '../../validators/validator_interface.dart';
import '../handler_interface.dart';
import '../../utils/permission_check_mixin.dart';
import '../../utils/permission_level.dart';

class CreateProject with PermissionCheckMixin implements IPostHandler {
  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async{
    final bool isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final credentials = await readJson(req, ProjectRequest.fromJson);
    validator.validate(credentials);
    final result = await repository.interact(connection: connection, credentials: credentials, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  @override
  List<ActionPermission> get permissionsList => [ActionPermission.canCreateProjects];

  @override
  IValidator validator = ProjectValidator();

  @override
  IRepository<DBConnection, ProjectRequest> get repository => CreateProjectRepository();
  
  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }
  
}