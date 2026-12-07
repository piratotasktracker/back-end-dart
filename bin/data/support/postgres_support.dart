import 'package:postgres/postgres.dart';

import '../../models/project_model.dart';
import '../../models/task_model.dart';
import '../../models/user_db_model.dart';

extension NamedQuery on Session {
  /// Runs [sql] with `@name` placeholders bound from [parameters].
  Future<Result> query(String sql, [Map<String, Object?> parameters = const {}]) =>
      execute(Sql.named(sql), parameters: parameters);
}

int parseId(String? raw) {
  final id = int.tryParse(raw ?? '');
  if (id == null) {
    throw const FormatException('Invalid id');
  }
  return id;
}

int? parseOptionalId(String? raw) => raw == null || raw.isEmpty ? null : parseId(raw);

String isoDate(Object? value) => value is DateTime ? value.toUtc().toIso8601String() : '${value ?? ''}';

String userColumns(String alias, [String prefix = '']) =>
    '$alias.id AS ${prefix}id, $alias.email AS ${prefix}email, $alias.full_name AS ${prefix}full_name, '
    '$alias.avatar AS ${prefix}avatar, $alias.role AS ${prefix}role';

UserResponse userFromRow(Map<String, dynamic> row, [String prefix = '']) => UserResponse(
      id: '${row['${prefix}id']}',
      email: row['${prefix}email'] as String,
      fullName: row['${prefix}full_name'] as String,
      avatar: row['${prefix}avatar'] as String?,
      roleId: row['${prefix}role']?.toString() ?? '',
    );

/// JSON array of a project's team members, shaped like [UserResponse.toJson].
const teamMembersJson = '''
  COALESCE(
    json_agg(json_build_object(
      'id', u.id::text, 'email', u.email, 'full_name', u.full_name,
      'avatar', u.avatar, 'roleId', COALESCE(u.role::text, '')
    ) ORDER BY u.id) FILTER (WHERE u.id IS NOT NULL),
    '[]'
  )''';

/// Tasks joined with their creator and assignee, so lists need one query.
final taskSelect = '''
  SELECT t.id, t.name, t.description, t.status, t.project_id, t.created_by_id, t.assignee_id,
         t.created_at, t.updated_at,
         ${userColumns('c', 'creator_')},
         ${userColumns('a', 'assignee_')}
  FROM tasks t
  JOIN users c ON c.id = t.created_by_id
  LEFT JOIN users a ON a.id = t.assignee_id
''';

/// Non-admin callers see tasks they created, are assigned to, or whose project they belong to.
const taskVisibleTo = '''
  (@all::boolean OR t.created_by_id = @userId OR t.assignee_id = @userId
   OR EXISTS (SELECT 1 FROM project_team_members m WHERE m.project_id = t.project_id AND m.user_id = @userId))''';

TaskResponse taskFromRow(Map<String, dynamic> row, {List<ChildTaskResponse> linkedTasks = const []}) => TaskResponse(
      id: '${row['id']}',
      name: row['name'] as String,
      description: row['description'] as String? ?? '',
      status: row['status'] as String?,
      projectId: '${row['project_id']}',
      createdById: '${row['created_by_id']}',
      assigneeId: row['assignee_id']?.toString(),
      createdAt: isoDate(row['created_at']),
      updatedAt: isoDate(row['updated_at']),
      createdBy: userFromRow(row, 'creator_'),
      assignee: row['assignee_id'] == null ? null : userFromRow(row, 'assignee_'),
      linkedTasks: linkedTasks,
    );

ChildTaskResponse childTaskFromRow(Map<String, dynamic> row) => ChildTaskResponse(
      id: '${row['id']}',
      name: row['name'] as String,
      description: row['description'] as String? ?? '',
      status: row['status'] as String?,
      projectId: '${row['project_id']}',
      createdById: '${row['created_by_id']}',
      assigneeId: row['assignee_id']?.toString(),
      createdAt: isoDate(row['created_at']),
      updatedAt: isoDate(row['updated_at']),
    );

/// Postgres error codes the API maps to client errors.
abstract final class PgCodes {
  static const uniqueViolation = '23505';
  static const foreignKeyViolation = '23503';
}

/// Projects with their team members aggregated into one row each.
String projectSelect(String condition) => '''
  SELECT p.id, p.name, p.description, p.created_at, p.updated_at, $teamMembersJson AS team_members
  FROM projects p
  LEFT JOIN project_team_members ptm ON ptm.project_id = p.id
  LEFT JOIN users u ON u.id = ptm.user_id
  WHERE $condition
  GROUP BY p.id
  ORDER BY p.id''';

const projectVisibleTo = '''
  (@all::boolean OR EXISTS (SELECT 1 FROM project_team_members m WHERE m.project_id = p.id AND m.user_id = @userId))''';

ProjectResponse projectFromRow(Map<String, dynamic> row) => ProjectResponse(
      id: '${row['id']}',
      name: row['name'] as String,
      description: row['description'] as String? ?? '',
      createdAt: isoDate(row['created_at']),
      updatedAt: isoDate(row['updated_at']),
      teamMembers: [
        for (final member in row['team_members'] as List) UserResponse.fromJson((member as Map).cast<String, dynamic>()),
      ],
    );
