import 'package:mongo_dart/mongo_dart.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../../db_connection.dart';
import 'postgres_support.dart';

/// Page of an activity feed. [projectId] is null for the feed across every
/// project the caller can see.
class ActivityPage {
  const ActivityPage({this.projectId, this.limit = ActivityQuery.defaultLimit, this.before});

  final String? projectId;
  final int limit;

  /// Id of the oldest entry already shown.
  final String? before;
}

/// Activity rows with their actor, newest first, starting below `@before`.
String activityRows(String condition) => '''
  SELECT a.id, a.type, a.project_id, a.task_id, a.details, a.created_at, ${userColumns('u', 'actor_')}
  FROM activities a
  LEFT JOIN users u ON u.id = a.actor_id
  WHERE $condition AND a.id < @before
  ORDER BY a.id DESC
  LIMIT @limit''';

/// `a.id < @before` with no cursor: larger than any bigserial id.
const noCursor = 9223372036854775807;

Activity activityFromRow(Map<String, dynamic> row) => Activity(
      id: '${row['id']}',
      type: ActivityType.fromWire(row['type'] as String),
      projectId: '${row['project_id']}',
      taskId: row['task_id']?.toString(),
      actor: row['actor_id'] == null ? null : userFromRow(row, 'actor_'),
      details: (row['details'] as Map).cast<String, dynamic>(),
      createdAt: isoDate(row['created_at']),
    );

/// Changed field names of an update, in a fixed order.
List<String> changedFields(Map<String, dynamic> before, Map<String, Object?> after) => [
      for (final MapEntry(:key, :value) in after.entries)
        if ((before[key] ?? '') != (value ?? '')) key,
    ];

Map<String, dynamic> activityDocument({
  required ActivityType type,
  required String projectId,
  required String actorId,
  String? taskId,
  Map<String, Object?> details = const {},
}) =>
    {
      'type': type.wire,
      'projectId': projectId,
      'taskId': taskId,
      'actorId': actorId,
      'details': details,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };

Future<void> recordMongo(MongoConnection connection, List<Map<String, dynamic>> events) async {
  if (events.isNotEmpty) {
    await connection.activities.insertMany(events);
  }
}

Activity activityFromMongo(Map<String, dynamic> document, Map<String, User> users) => Activity(
      id: (document['_id'] as ObjectId).oid,
      type: ActivityType.fromWire(document['type'] as String),
      projectId: document['projectId'] as String,
      taskId: document['taskId'] as String?,
      actor: users[document['actorId']],
      details: (document['details'] as Map?)?.cast<String, dynamic>() ?? const {},
      createdAt: document['created_at'] as String,
    );
