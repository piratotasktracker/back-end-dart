import 'package:mongo_dart/mongo_dart.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import '../../models/task_model.dart';
import '../../models/user_db_model.dart';
import '../../utils/error_handler.dart';

/// Loads every referenced user in one query instead of one per item.
Future<Map<String, User>> usersByIds(MongoConnection connection, Iterable<String?> ids) async {
  final unique = ids.whereType<String>().where((id) => id.isNotEmpty).toSet();
  if (unique.isEmpty) {
    return const {};
  }
  final raw = await connection.users.find(where.oneFrom('_id', unique.map(ObjectId.fromHexString).toList())).toList();
  return {
    for (final user in raw.map(UserDBMongo.fromJson)) user.id: user.toUser(),
  };
}

/// Stand-in for a user that no longer exists, so one dangling reference does
/// not fail the whole list.
User missingUser(String id) =>
    User(id: id, email: '', fullName: 'Unknown user', roleId: '');

/// The task if the caller may see it: admins, its author and assignee, and
/// members of its project. Anything else is reported as missing.
Future<TaskDBMongo> visibleTask(MongoConnection connection, String taskId, String? userId, {required bool all}) async {
  final raw = await connection.tasks.findOne(where.eq('_id', ObjectId.fromHexString(taskId)));
  if (raw == null) {
    throw const NotFoundException('Task not found');
  }
  final task = TaskDBMongo.fromJson(raw);
  if (!all && task.createdById != userId && task.assigneeId != userId) {
    final project = await connection.projects.findOne(
      where.eq('_id', ObjectId.fromHexString(task.projectId)).eq('teamMembers', userId).fields(['_id']),
    );
    if (project == null) {
      throw const NotFoundException('Task not found');
    }
  }
  return task;
}
