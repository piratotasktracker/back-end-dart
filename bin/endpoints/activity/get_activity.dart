import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../data/activity/get_activity_repository.dart';
import '../../data/repository_interface.dart';
import '../../data/support/activity_support.dart';
import '../../db_connection.dart';
import '../../utils/permission_check_mixin.dart';
import '../handler_interface.dart';

/// Activity feed across the caller's projects, or of one project when the
/// route has an `id`.
class GetActivity with PermissionCheckMixin implements IHandler {
  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async {
    final isBypassed = await checkPermissions(permissionsList: permissionsList, connection: connection, params: req);
    final query = req.url.queryParameters;
    final limit = query[ActivityQuery.limit];
    final page = ActivityPage(
      projectId: req.params['id'],
      limit: limit == null ? ActivityQuery.defaultLimit : _limit(limit),
      before: query[ActivityQuery.before],
    );
    final result = await repository.interact(connection: connection, credentials: page, params: req, isBypassed: isBypassed);
    return Response.ok(result.$2);
  }

  int _limit(String raw) {
    final limit = int.tryParse(raw);
    if (limit == null || limit < 1 || limit > ActivityQuery.maxLimit) {
      throw FormatException('limit must be between 1 and ${ActivityQuery.maxLimit}');
    }
    return limit;
  }

  @override
  List<Permission> get permissionsList => [Permission.canGetProjects];

  @override
  IRepository<DBConnection, ActivityPage> get repository => GetActivityRepository();

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }
}
