@Tags(['postgres'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import '../bin/data/support/postgres_support.dart';
import '../bin/db_connection.dart';
import '../bin/router/router.dart';
import '../bin/utils/jwt_provider.dart';
import '../bin/utils/role_cache.dart';

/// End-to-end API tests against a real PostgreSQL database.
///
/// Run with `TEST_POSTGRES_URI=postgres://user@localhost:5432/task_tracker_test?sslmode=disable dart test -t postgres`.
/// The database is wiped, so its name must contain "test".
void main() {
  final uri = Platform.environment['TEST_POSTGRES_URI'];
  if (uri == null || !Uri.parse(uri).path.contains('test')) {
    test('postgres integration', () {}, skip: 'Set TEST_POSTGRES_URI to a database whose name contains "test"');
    return;
  }

  late PostgreConnection connection;
  late Handler api;
  late int memberRoleId;
  late int adminRoleId;
  late String adminToken;
  late String memberToken;
  late String outsiderToken;
  late String memberId;
  late String projectId;
  late String taskId;

  Future<(int, dynamic)> call(String method, String path, {String? token, Object? body}) async {
    final response = await api(Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
      body: body == null ? null : json.encode(body),
    ));
    final text = await response.readAsString();
    return (response.statusCode, text.isEmpty ? null : _tryDecode(text));
  }

  Future<String> login(String email, String password) async {
    final (status, body) = await call('POST', '/login', body: {'email': email, 'password': password});
    expect(status, 200, reason: '$body');
    return body['token'] as String;
  }

  setUpAll(() async {
    connection = PostgreConnection(poolSize: 4);
    await connection.initialize(connectionString: uri);
    await connection.db.execute('DROP SCHEMA public CASCADE');
    await connection.db.execute('CREATE SCHEMA public');
    for (final statement in File('db/postgres/schema.sql').readAsStringSync().split(';')) {
      if (statement.trim().isNotEmpty) await connection.db.execute(statement);
    }

    adminRoleId = (await connection.db.query(
      "INSERT INTO roles (name, is_admin) VALUES ('Admin', true) RETURNING id",
    )).first[0] as int;
    memberRoleId = (await connection.db.query(
      "INSERT INTO roles (name, can_get_projects, can_get_tasks, can_create_tasks, can_get_users) "
      "VALUES ('Member', true, true, true, true) RETURNING id",
    )).first[0] as int;
    await connection.db.query(
      "INSERT INTO users (email, full_name, password, role) VALUES ('admin@tracker.test', 'Admin', @hash, @role)",
      {'hash': BCrypt.hashpw('admin-password', BCrypt.gensalt(logRounds: 4)), 'role': adminRoleId},
    );

    final router = AppRouter(connection: connection, jwt: JwtProvider('test-secret'))..initialize();
    api = router.router.call;
    adminToken = await login('admin@tracker.test', 'admin-password');
  });

  tearDownAll(() => connection.close());

  test('sign-up refuses the admin role', () async {
    final (status, _) = await call('POST', '/signUp', body: {
      'email': 'sneaky@tracker.test', 'password': 'password1', 'full_name': 'Sneaky', 'roleId': '$adminRoleId',
    });
    expect(status, 403);
  });

  test('sign-up creates members and rejects duplicates', () async {
    for (final name in ['member', 'outsider']) {
      final (status, body) = await call('POST', '/signUp', body: {
        'email': '$name@tracker.test', 'password': 'password1', 'full_name': name, 'roleId': '$memberRoleId',
      });
      expect(status, 200, reason: '$body');
    }
    final (duplicate, _) = await call('POST', '/signUp', body: {
      'email': 'member@tracker.test', 'password': 'password1', 'full_name': 'again', 'roleId': '$memberRoleId',
    });
    expect(duplicate, 409);

    memberToken = await login('member@tracker.test', 'password1');
    outsiderToken = await login('outsider@tracker.test', 'password1');
    final (_, me) = await call('GET', '/me', token: memberToken);
    memberId = me['id'] as String;
    expect(me['roleId'], '$memberRoleId');
  });

  test('wrong password is 401', () async {
    final (status, _) = await call('POST', '/login', body: {'email': 'member@tracker.test', 'password': 'nope1234'});
    expect(status, 401);
  });

  test('members need permission to create projects', () async {
    final (status, _) = await call('POST', '/projects', token: memberToken, body: {
      'name': 'Nope', 'description': '', 'teamMembers': <String>[],
    });
    expect(status, 403);
  });

  test('admin creates a project with team members', () async {
    final (status, body) = await call('POST', '/projects', token: adminToken, body: {
      'name': 'Apollo', 'description': 'Moon', 'teamMembers': [memberId],
    });
    expect(status, 200, reason: '$body');

    final (_, projects) = await call('GET', '/projects', token: memberToken);
    expect(projects, hasLength(1));
    projectId = projects[0]['id'] as String;
    expect([for (final m in projects[0]['teamMembers']) m['id']], [memberId]);

    final (_, outsiderProjects) = await call('GET', '/projects', token: outsiderToken);
    expect(outsiderProjects, isEmpty);
    final (_, adminProjects) = await call('GET', '/projects', token: adminToken);
    expect(adminProjects, hasLength(1));
  });

  test('unknown team members are a bad request', () async {
    final (status, _) = await call('POST', '/projects', token: adminToken, body: {
      'name': 'Ghost', 'description': '', 'teamMembers': ['999999'],
    });
    expect(status, 400);
  });

  test('task author comes from the token', () async {
    final (status, body) = await call('POST', '/tasks', token: memberToken, body: {
      'name': 'Land', 'description': 'Eagle', 'projectId': projectId, 'assigneeId': memberId,
      'createdById': '1', 'status': 'open', 'linkedTasks': <String>[],
    });
    expect(status, 200, reason: '$body');

    final (_, mine) = await call('GET', '/tasks/me', token: memberToken);
    expect(mine, hasLength(1));
    taskId = mine[0]['id'] as String;
    expect(mine[0]['createdBy']['id'], memberId);
    expect(mine[0]['assignee']['id'], memberId);
    expect(mine[0]['status'], 'open');
  });

  test('project tasks and single task respect membership', () async {
    final (listStatus, list) = await call('GET', '/projects/$projectId/tasks/', token: memberToken);
    expect(listStatus, 200);
    expect(list, hasLength(1));

    final (taskStatus, task) = await call('GET', '/tasks/$taskId', token: memberToken);
    expect(taskStatus, 200);
    expect(task['createdBy']['fullName'] ?? task['createdBy']['full_name'], 'member');

    expect((await call('GET', '/tasks/$taskId', token: outsiderToken)).$1, 404);
    expect((await call('GET', '/projects/$projectId/tasks/', token: outsiderToken)).$1, 404);
    expect((await call('GET', '/tasks/$taskId', token: adminToken)).$1, 200);
  });

  test('linked tasks are returned with the task', () async {
    final (status, _) = await call('POST', '/tasks', token: memberToken, body: {
      'name': 'Return', 'description': '', 'projectId': projectId, 'linkedTasks': [taskId],
    });
    expect(status, 200);
    final (_, mine) = await call('GET', '/tasks/me', token: memberToken);
    final second = mine.firstWhere((t) => t['name'] == 'Return');
    final (_, task) = await call('GET', '/tasks/${second['id']}', token: memberToken);
    expect([for (final t in task['linkedTasks']) t['id']], [taskId]);
  });

  test('updates and deletes need permissions and existing rows', () async {
    final update = {'name': 'Landed', 'description': '', 'projectId': projectId, 'status': 'done'};
    expect((await call('PUT', '/tasks/$taskId', token: memberToken, body: update)).$1, 403);
    expect((await call('PUT', '/tasks/$taskId', token: adminToken, body: update)).$1, 200);
    expect((await call('PUT', '/tasks/999999', token: adminToken, body: update)).$1, 404);
    final (_, task) = await call('GET', '/tasks/$taskId', token: adminToken);
    expect(task['name'], 'Landed');
    expect(task['createdBy']['id'], memberId);

    expect((await call('DELETE', '/tasks/$taskId', token: memberToken)).$1, 403);
    expect((await call('DELETE', '/tasks/abc', token: adminToken)).$1, 400);
  });

  test('roles can be managed and permission changes apply', () async {
    final (_, roles) = await call('GET', '/roles');
    expect([for (final r in roles) r['name']], ['Admin', 'Member']);

    final permissions = {
      'isAdmin': false,
      for (final p in ['canCreateProjects', 'canUpdateProjects', 'canDeleteProjects', 'canGetProjects',
          'canCreateTasks', 'canUpdateTasks', 'canDeleteTasks', 'canGetTasks', 'canUpdateUsers',
          'canDeleteUsers', 'canGetUsers', 'canCreateRoles', 'canUpdateRoles', 'canDeleteRoles', 'canGetRoles'])
        p: true,
    };
    expect((await call('POST', '/roles', token: adminToken, body: {...permissions, 'name': 'Lead'})).$1, 200);
    expect((await call('POST', '/roles', token: adminToken, body: {...permissions, 'name': 'Lead'})).$1, 409);

    RoleCache.instance.invalidate('$memberRoleId');
    expect((await call('PUT', '/roles/$memberRoleId', token: adminToken, body: {...permissions, 'name': 'Member'})).$1, 200);
    expect((await call('DELETE', '/tasks/$taskId', token: memberToken)).$1, 200);
    expect((await call('DELETE', '/tasks/$taskId', token: memberToken)).$1, 404);

    expect((await call('DELETE', '/roles/$memberRoleId', token: adminToken)).$1, 409);
  });

  test('users endpoints', () async {
    final (_, users) = await call('GET', '/users', token: adminToken);
    expect([for (final u in users) u['email']], containsAll(['admin@tracker.test', 'member@tracker.test']));
    expect(users.first.containsKey('password'), isFalse);
    expect((await call('GET', '/users/$memberId', token: adminToken)).$1, 200);
    expect((await call('GET', '/users/999999', token: adminToken)).$1, 404);
  });

  test('activity feed records task and project changes', () async {
    final (status, feed) = await call('GET', '/projects/$projectId/activity', token: memberToken);
    expect(status, 200, reason: '$feed');
    expect([for (final a in feed) a['type']], [
      'task_deleted',
      'task_updated',
      'task_status_changed',
      'task_assigned',
      'task_created',
      'task_assigned',
      'task_created',
      'project_created',
    ]);
    expect(feed[0]['details']['taskName'], 'Landed');
    expect(feed[0]['actor']['id'], memberId);
    expect(feed[1]['details']['fields'], ['name', 'description']);
    expect(feed[2]['details'], {'taskName': 'Landed', 'from': 'open', 'to': 'done'});
    expect(feed[3]['details'], containsPair('from', 'member'));
    expect(feed[3]['details'], containsPair('to', null));
    expect(feed[3]['actor']['email'], 'admin@tracker.test');
    expect(feed[5]['details'], containsPair('to', 'member'));
    expect(feed.last['details'], {'projectName': 'Apollo'});

    final (_, global) = await call('GET', '/activity', token: memberToken);
    expect([for (final a in global) a['id']], [for (final a in feed) a['id']]);

    final (_, firstPage) = await call('GET', '/activity?limit=3', token: memberToken);
    final (_, secondPage) = await call('GET', '/activity?limit=3&before=${firstPage.last['id']}', token: memberToken);
    expect([for (final a in [...firstPage, ...secondPage]) a['id']], [for (final a in feed.take(6)) a['id']]);

    expect((await call('GET', '/activity?limit=0', token: memberToken)).$1, 400);
    expect((await call('GET', '/projects/999999/activity', token: adminToken)).$1, 404);
    expect((await call('GET', '/projects/$projectId/activity', token: outsiderToken)).$1, 404);
    expect((await call('GET', '/activity', token: outsiderToken)).$2, isEmpty);
  });

  test('task comments', () async {
    final (_, mine) = await call('GET', '/tasks/me', token: memberToken);
    final task = mine.firstWhere((t) => t['name'] == 'Return')['id'] as String;
    final path = '/tasks/$task/comments';

    final (status, comment) = await call('POST', path, token: memberToken, body: {'text': 'Done, please review'});
    expect(status, 200, reason: '$comment');
    expect(comment['text'], 'Done, please review');
    expect(comment['taskId'], task);
    expect(comment['author']['id'], memberId);

    expect((await call('POST', path, token: memberToken, body: {'text': '  '})).$1, 400);
    expect((await call('POST', path, token: memberToken, body: {'text': 'x' * 5001})).$1, 400);
    expect((await call('POST', path, token: outsiderToken, body: {'text': 'hi'})).$1, 404);
    expect((await call('GET', path, token: outsiderToken)).$1, 404);
    expect((await call('GET', '/tasks/999999/comments', token: adminToken)).$1, 404);

    final (_, adminComment) = await call('POST', path, token: adminToken, body: {'text': 'Looks good'});
    final (listStatus, list) = await call('GET', path, token: memberToken);
    expect(listStatus, 200);
    expect([for (final c in list) c['text']], ['Done, please review', 'Looks good']);

    final (_, feed) = await call('GET', '/projects/$projectId/activity?limit=2', token: memberToken);
    expect([for (final a in feed) a['type']], ['comment_added', 'comment_added']);
    expect(feed[1]['details'], {'taskName': 'Return', 'commentId': comment['id'], 'text': 'Done, please review'});

    expect((await call('DELETE', '$path/${adminComment['id']}', token: memberToken)).$1, 403);
    expect((await call('DELETE', '$path/${comment['id']}', token: memberToken)).$1, 200);
    expect((await call('DELETE', '$path/${comment['id']}', token: memberToken)).$1, 404);
    expect((await call('DELETE', '$path/${adminComment['id']}', token: adminToken)).$1, 200);
    expect((await call('GET', path, token: memberToken)).$2, isEmpty);
    final (_, after) = await call('GET', '/projects/$projectId/activity', token: memberToken);
    expect([for (final a in after) a['type']], isNot(contains('comment_added')));
  });

  test('adding team members is recorded and opens the feed', () async {
    final (_, outsider) = await call('GET', '/me', token: outsiderToken);
    final (status, _) = await call('PUT', '/projects/$projectId', token: adminToken, body: {
      'name': 'Apollo', 'description': 'Moon', 'teamMembers': [memberId, outsider['id']],
    });
    expect(status, 200);
    final (_, unchanged) = await call('PUT', '/projects/$projectId', token: adminToken, body: {
      'name': 'Apollo', 'description': 'Moon', 'teamMembers': [memberId, outsider['id']],
    });
    expect(unchanged, isNotNull);

    final (feedStatus, feed) = await call('GET', '/projects/$projectId/activity?limit=2', token: outsiderToken);
    expect(feedStatus, 200);
    expect(feed[0]['type'], 'project_member_added');
    expect(feed[0]['details'], containsPair('memberName', 'outsider'));
    expect(feed[1]['type'], isNot('project_member_added'));
  });

  test('deleting a project removes its tasks', () async {
    expect((await call('DELETE', '/projects/$projectId', token: adminToken)).$1, 200);
    expect((await call('DELETE', '/projects/$projectId', token: adminToken)).$1, 404);
    final remaining = await connection.db.query('SELECT count(*) FROM tasks');
    expect(remaining.first[0], 0);
  });
}

dynamic _tryDecode(String text) {
  try {
    return json.decode(text);
  } on FormatException {
    return text;
  }
}
