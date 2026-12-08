import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../endpoints/activity/get_activity.dart';
import '../endpoints/auth/login.dart';
import '../endpoints/auth/sign_up.dart';
import '../endpoints/comments/create_comment.dart';
import '../endpoints/comments/delete_comment.dart';
import '../endpoints/comments/get_comments.dart';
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
    router.get(ApiRoutes.users, authorizedPipeline 
      .addHandler(GetUsers().handler(connection: connection)));
    router.get(ApiRoutes.user, authorizedPipeline 
      .addHandler(GetUser().handler(connection: connection)));
    router.get(ApiRoutes.me, authorizedPipeline 
      .addHandler(GetMe().handler(connection: connection)));

    //project management
    router.post(ApiRoutes.projects, authorizedPipeline
      .addHandler(CreateProject().handler(connection: connection)));
    router.get(ApiRoutes.projects, authorizedPipeline
      .addHandler(GetProjects().handler(connection: connection)));
    router.get(ApiRoutes.project, authorizedPipeline
      .addHandler(GetProject().handler(connection: connection)));
    router.put(ApiRoutes.project, authorizedPipeline
      .addHandler(UpdateProject().handler(connection: connection)));
    router.delete(ApiRoutes.project, authorizedPipeline
      .addHandler(DeleteProject().handler(connection: connection)));

    //task management
    router.post(ApiRoutes.tasks, authorizedPipeline
      .addHandler(CreateTask().handler(connection: connection)));
    router.get(ApiRoutes.myTasks, authorizedPipeline
      .addHandler(GetMyTasks().handler(connection: connection)));
    router.get(ApiRoutes.task, authorizedPipeline
      .addHandler(GetTask().handler(connection: connection)));
    router.get(ApiRoutes.projectTasks, authorizedPipeline
      .addHandler(GetTasksByProjectId().handler(connection: connection)));
    router.put(ApiRoutes.task, authorizedPipeline
      .addHandler(UpdateTask().handler(connection: connection)));
    router.delete(ApiRoutes.task, authorizedPipeline
      .addHandler(DeleteTask().handler(connection: connection)));

    //comments
    router.get(ApiRoutes.taskComments, authorizedPipeline
      .addHandler(GetComments().handler(connection: connection)));
    router.post(ApiRoutes.taskComments, authorizedPipeline
      .addHandler(CreateComment().handler(connection: connection)));
    router.delete(ApiRoutes.taskComment, authorizedPipeline
      .addHandler(DeleteComment().handler(connection: connection)));

    //activity
    router.get(ApiRoutes.activity, authorizedPipeline
      .addHandler(GetActivity().handler(connection: connection)));
    router.get(ApiRoutes.projectActivity, authorizedPipeline
      .addHandler(GetActivity().handler(connection: connection)));

    //roles management
    router.post(ApiRoutes.roles, authorizedPipeline
      .addHandler(CreateRole().handler(connection: connection)));
    router.delete(ApiRoutes.role, authorizedPipeline
      .addHandler(DeleteRole().handler(connection: connection)));
    router.put(ApiRoutes.role, authorizedPipeline
      .addHandler(UpdateRole().handler(connection: connection)));
    //</protected>
    
    //<public>

    router.get(ApiRoutes.health, unauthorizedPipeline.addHandler(CheckIfAlive.handler(connection: connection)));
    router.get(ApiRoutes.roles, unauthorizedPipeline
      .addHandler(GetRoles().handler(connection: connection)));
    router.post(ApiRoutes.login, unauthorizedPipeline.addHandler(Login(jwt).handler(connection: connection)));
    router.post(ApiRoutes.signUp, unauthorizedPipeline.addHandler(SignUp().handler(connection: connection)));

    //</public>
  }
    
}
