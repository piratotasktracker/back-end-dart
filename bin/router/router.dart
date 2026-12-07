import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../endpoints/auth/login.dart';
import '../endpoints/auth/sign_up.dart';
import '../endpoints/projects/create_project.dart';
import '../endpoints/projects/delete_project.dart';
import '../endpoints/projects/get_project.dart';
import '../endpoints/projects/get_projects.dart';
import '../endpoints/projects/update_project.dart';
import '../endpoints/roles/create_role.dart';
import '../endpoints/roles/delete_role.dart';
import '../endpoints/roles/get_roles.dart';
import '../endpoints/roles/update_role.dart';
import '../endpoints/tasks/create_task.dart';
import '../endpoints/tasks/delete_task.dart';
import '../endpoints/tasks/get_my_tasks.dart';
import '../endpoints/tasks/get_task.dart';
import '../endpoints/tasks/get_tasks_by_project_id.dart';
import '../endpoints/tasks/update_task.dart';
import '../endpoints/users/get_me.dart';
import '../endpoints/users/get_user.dart';
import '../endpoints/users/get_users.dart';
import '../middlewares/check_authorization.dart';
import '../db_connection.dart';
import '../middlewares/error_middleware.dart';
import '../utils/jwt_provider.dart';

class CheckIfAlive{

  static Response _rootHandler(Request req, DBConnection connection) {
    return Response.ok('Service alive');
  }

  static Handler handler({required DBConnection connection}) {
    return (Request req) => _rootHandler(req, connection);
  }
}

class AppRouter{

  AppRouter({
    required this.connection,
    required this.jwt,
  });
  final DBConnection connection;
  final JwtProvider jwt;

  final router = Router();

  void initialize(){

    final authorizedPipeline = Pipeline().addMiddleware(checkAuthorization(jwt)).addMiddleware(errorHandlingMiddleware());
    final unauthorizedPipeline = Pipeline().addMiddleware(errorHandlingMiddleware());

    //<protected>

    //user management
    router.get(_AppRoutes.users, authorizedPipeline 
      .addHandler(GetUsers().handler(connection: connection)));
    router.get(_AppRoutes.user, authorizedPipeline 
      .addHandler(GetUser().handler(connection: connection)));
    router.get(_AppRoutes.me, authorizedPipeline 
      .addHandler(GetMe().handler(connection: connection)));

    //project management
    router.post(_AppRoutes.projects, authorizedPipeline
      .addHandler(CreateProject().handler(connection: connection)));
    router.get(_AppRoutes.projects, authorizedPipeline
      .addHandler(GetProjects().handler(connection: connection)));
    router.get(_AppRoutes.project, authorizedPipeline
      .addHandler(GetProject().handler(connection: connection)));
    router.put(_AppRoutes.project, authorizedPipeline
      .addHandler(UpdateProject().handler(connection: connection)));
    router.delete(_AppRoutes.project, authorizedPipeline
      .addHandler(DeleteProject().handler(connection: connection)));

    //task management
    router.post(_AppRoutes.tasks, authorizedPipeline
      .addHandler(CreateTask().handler(connection: connection)));
    router.get(_AppRoutes.myTasks, authorizedPipeline
      .addHandler(GetMyTasks().handler(connection: connection)));
    router.get(_AppRoutes.task, authorizedPipeline
      .addHandler(GetTask().handler(connection: connection)));
    router.get(_AppRoutes.taskByProjectId, authorizedPipeline
      .addHandler(GetTasksByProjectId().handler(connection: connection)));
    router.put(_AppRoutes.task, authorizedPipeline
      .addHandler(UpdateTask().handler(connection: connection)));
    router.delete(_AppRoutes.task, authorizedPipeline
      .addHandler(DeleteTask().handler(connection: connection)));

    //roles management
    router.post(_AppRoutes.roles, authorizedPipeline
      .addHandler(CreateRole().handler(connection: connection)));
    router.delete(_AppRoutes.role, authorizedPipeline
      .addHandler(DeleteRole().handler(connection: connection)));
    router.put(_AppRoutes.role, authorizedPipeline
      .addHandler(UpdateRole().handler(connection: connection)));
    //</protected>
    
    //<public>

    router.get(_AppRoutes.checkAlive, unauthorizedPipeline.addHandler(CheckIfAlive.handler(connection: connection)));
    router.get(_AppRoutes.roles, unauthorizedPipeline
      .addHandler(GetRoles().handler(connection: connection)));
    router.post(_AppRoutes.login, unauthorizedPipeline.addHandler(Login(jwt).handler(connection: connection)));
    router.post(_AppRoutes.signUp, unauthorizedPipeline.addHandler(SignUp().handler(connection: connection)));

    //</public>
  }
    
}

class _AppRoutes{
  static const String checkAlive = '/';
  static const String users = '/users';
  static const String user = '/users/<id>';
  static const String me = '/me';
  static const String projects = '/projects';
  static const String project = '/projects/<id>';
  static const String task = '/tasks/<id>';
  static const String taskByProjectId = '/projects/<id>/tasks/';
  static const String tasks = '/tasks';
  static const String myTasks = '/tasks/me';
  static const String signUp = '/signUp';
  static const String login = '/login';
  static const String roles = '/roles';
  static const String role = '/roles/<id>';
}