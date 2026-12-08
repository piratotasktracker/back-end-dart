import 'dart:io';

import 'package:args/args.dart';
import 'package:bcrypt/bcrypt.dart';
import 'package:mongo_dart/mongo_dart.dart';
import 'package:postgres/postgres.dart';

import 'seed_data.dart';

const _localHosts = {'localhost', '127.0.0.1', '::1', 'mongo', 'postgres'};

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('db-uri', defaultsTo: 'mongodb://localhost:27017/task_tracker')
    ..addOption('users', defaultsTo: '50', help: 'Number of load-test users.')
    ..addOption('projects', defaultsTo: '5')
    ..addOption('tasks-per-user', defaultsTo: '5')
    ..addFlag('reset', help: 'Drop users, roles, projects and tasks first.')
    ..addFlag('allow-remote', help: 'Allow seeding a non-local database.')
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln('Seeds a MongoDB or PostgreSQL database with roles, users, projects and tasks.\n${parser.usage}');
    return;
  }

  final uri = args.option('db-uri')!;
  if (!_localHosts.contains(Uri.parse(uri).host) && !args.flag('allow-remote')) {
    stderr.writeln('Refusing to seed non-local database $uri (pass --allow-remote).');
    exit(64);
  }
  final userCount = int.parse(args.option('users')!);
  final projectCount = int.parse(args.option('projects')!);
  final tasksPerUser = int.parse(args.option('tasks-per-user')!);

  final seed = Uri.parse(uri).scheme.startsWith('postgres') ? _seedPostgres : _seedMongo;
  await seed(uri, userCount, projectCount, tasksPerUser, reset: args.flag('reset'));
}

const _permissions = [
  'canCreateProjects',
  'canUpdateProjects',
  'canDeleteProjects',
  'canGetProjects',
  'canCreateTasks',
  'canUpdateTasks',
  'canDeleteTasks',
  'canGetTasks',
  'canUpdateUsers',
  'canDeleteUsers',
  'canGetUsers',
  'canCreateRoles',
  'canUpdateRoles',
  'canDeleteRoles',
  'canGetRoles',
];

/// Members may do everything except managing roles and deleting.
bool _memberMay(String permission) => !permission.contains('Roles') && !permission.startsWith('canDelete');

String _snake(String camel) => camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

Future<void> _seedMongo(String uri, int userCount, int projectCount, int tasksPerUser, {required bool reset}) async {
  final db = Db(uri);
  await db.open();
  try {
    if (reset) {
      for (final name in ['users', 'roles', 'projects', 'tasks', 'activities', 'comments']) {
        await db.collection(name).deleteMany(<String, Object>{});
      }
    }
    final roles = db.collection('roles');
    final users = db.collection('users');
    final projects = db.collection('projects');
    final tasks = db.collection('tasks');

    if (await users.findOne(where.eq('email', adminEmail)) != null) {
      stderr.writeln('Database is already seeded; pass --reset to reseed.');
      exit(65);
    }

    final adminRoleId = ObjectId();
    final memberRoleId = ObjectId();
    await roles.insertMany([_role(adminRoleId, 'Admin', isAdmin: true), _role(memberRoleId, 'Member', isAdmin: false)]);

    // Hash once: bcrypt is deliberately slow and every load user shares a password.
    final loadHash = BCrypt.hashpw(loadUserPassword, BCrypt.gensalt());
    final adminId = ObjectId();
    final loadIds = List.generate(userCount, (_) => ObjectId());
    await users.insertMany([
      _user(adminId, adminEmail, 'Admin', BCrypt.hashpw(adminPassword, BCrypt.gensalt()), adminRoleId),
      for (var i = 0; i < userCount; i++) _user(loadIds[i], loadUserEmail(i), 'Load User $i', loadHash, memberRoleId),
    ]);

    final now = DateTime.now().toIso8601String();
    final projectIds = List.generate(projectCount, (_) => ObjectId());
    await projects.insertMany([
      for (var p = 0; p < projectCount; p++)
        {
          '_id': projectIds[p],
          'name': 'Project $p',
          'description': 'Seeded project',
          'teamMembers': [adminId.oid, for (final id in loadIds) id.oid],
          'created_at': now,
          'updated_at': now,
        },
    ]);

    final taskDocs = [
      for (var u = 0; u < userCount; u++)
        for (var t = 0; t < tasksPerUser; t++)
          {
            '_id': ObjectId(),
            'name': 'Task $t of user $u',
            'description': 'Seeded task',
            'projectId': projectIds[(u + t) % projectCount].oid,
            'createdById': adminId.oid,
            'assigneeId': loadIds[u].oid,
            'linkedTasks': <String>[],
            'status': 'open',
            'created_at': now,
            'updated_at': now,
          },
    ];
    if (taskDocs.isNotEmpty) {
      await tasks.insertMany(taskDocs);
    }

    final commentIds = {for (final task in taskDocs) task['_id']: ObjectId()};
    if (taskDocs.isNotEmpty) {
      await db.collection('comments').insertMany([
        for (final task in taskDocs)
          {
            '_id': commentIds[task['_id']],
            'taskId': (task['_id'] as ObjectId).oid,
            'authorId': task['assigneeId'],
            'text': 'Seeded comment',
            'created_at': now,
          },
      ]);
    }

    Map<String, Object?> activity(String type, String projectId, String? taskId, Map<String, Object?> details) => {
          'type': type,
          'projectId': projectId,
          'taskId': taskId,
          'actorId': adminId.oid,
          'details': details,
          'created_at': now,
        };
    await db.collection('activities').insertMany([
      for (var p = 0; p < projectCount; p++) activity('project_created', projectIds[p].oid, null, {'projectName': 'Project $p'}),
      for (var u = 0; u < userCount; u++)
        for (final task in taskDocs.skip(u * tasksPerUser).take(tasksPerUser)) ...[
          activity('task_created', task['projectId'] as String, (task['_id'] as ObjectId).oid, {'taskName': task['name']}),
          activity('task_assigned', task['projectId'] as String, (task['_id'] as ObjectId).oid, {
            'taskName': task['name'],
            'fromId': null,
            'from': null,
            'toId': loadIds[u].oid,
            'to': 'Load User $u',
          }),
          activity('comment_added', task['projectId'] as String, (task['_id'] as ObjectId).oid, {
            'taskName': task['name'],
            'commentId': (commentIds[task['_id']]!).oid,
            'text': 'Seeded comment',
          }),
        ],
    ]);

    stdout.writeln('Seeded 2 roles, ${userCount + 1} users, $projectCount projects, ${taskDocs.length} tasks.');
    stdout.writeln('Admin: $adminEmail; load users: ${loadUserEmail(0)}..${loadUserEmail(userCount - 1)}.');
  } finally {
    await db.close();
  }
}

Future<void> _seedPostgres(String uri, int userCount, int projectCount, int tasksPerUser, {required bool reset}) async {
  final pool = Pool.withUrl(uri);
  Future<Result> sql(Session session, String query, [Map<String, Object?> params = const {}]) =>
      session.execute(Sql.named(query), parameters: params);
  try {
    if (reset) {
      await sql(
        pool,
        'TRUNCATE comments, activities, task_linked_tasks, tasks, project_team_members, projects, users, roles RESTART IDENTITY CASCADE',
      );
    }
    if ((await sql(pool, 'SELECT 1 FROM users WHERE email = @email', {'email': adminEmail})).isNotEmpty) {
      stderr.writeln('Database is already seeded; pass --reset to reseed.');
      exit(65);
    }
    final adminHash = BCrypt.hashpw(adminPassword, BCrypt.gensalt());
    final loadHash = BCrypt.hashpw(loadUserPassword, BCrypt.gensalt());
    final taskCount = await pool.runTx((tx) async {
      final columns = _permissions.map(_snake).join(', ');
      Future<int> role(String name, bool isAdmin) async =>
          (await sql(
                tx,
                'INSERT INTO roles (name, is_admin, $columns) '
                'VALUES (@name, @isAdmin, ${_permissions.map((p) => '@$p').join(', ')}) RETURNING id',
                {'name': name, 'isAdmin': isAdmin, for (final p in _permissions) p: isAdmin || _memberMay(p)},
              )).first[0]
              as int;
      final adminRole = await role('Admin', true);
      final memberRole = await role('Member', false);

      final adminId =
          (await sql(
                tx,
                "INSERT INTO users (email, full_name, password, role) VALUES (@email, 'Admin', @hash, @role) RETURNING id",
                {'email': adminEmail, 'hash': adminHash, 'role': adminRole},
              )).first[0]
              as int;
      final loadIds = [
        for (final row in await sql(
          tx,
          "INSERT INTO users (email, full_name, password, role) "
          "SELECT 'load-' || i || '@tracker.test', 'Load User ' || i, @hash, @role FROM generate_series(0, @count - 1) i "
          'ORDER BY i RETURNING id',
          {'hash': loadHash, 'role': memberRole, 'count': userCount},
        ))
          row[0] as int,
      ];
      final projectIds = [
        for (final row in await sql(
          tx,
          "INSERT INTO projects (name, description) SELECT 'Project ' || i, 'Seeded project' "
          'FROM generate_series(0, @count - 1) i ORDER BY i RETURNING id',
          {'count': projectCount},
        ))
          row[0] as int,
      ];
      await sql(
        tx,
        'INSERT INTO project_team_members (project_id, user_id) SELECT p, u FROM unnest(@projects::int[]) p, unnest(@users::int[]) u',
        {
          'projects': projectIds,
          'users': [adminId, ...loadIds],
        },
      );
      final inserted = await sql(
        tx,
        "INSERT INTO tasks (name, description, status, project_id, created_by_id, assignee_id) "
        "SELECT 'Task ' || t || ' of user ' || u.i, 'Seeded task', 'open', "
        '(@projects::int[])[1 + (u.i + t) % @projectCount], @adminId, u.id '
        'FROM unnest(@users::int[]) WITH ORDINALITY u(id, i), generate_series(0, @perUser - 1) t',
        {
          'projects': projectIds,
          'projectCount': projectCount,
          'adminId': adminId,
          'users': loadIds,
          'perUser': tasksPerUser,
        },
      );
      await sql(
        tx,
        'INSERT INTO activities (project_id, actor_id, type, details) '
        "SELECT id, @adminId, 'project_created', jsonb_build_object('projectName', name) FROM projects ORDER BY id",
        {'adminId': adminId},
      );
      await sql(
        tx,
        'INSERT INTO activities (project_id, task_id, actor_id, type, details) '
        'SELECT t.project_id, t.id, t.created_by_id, e.type, CASE e.type '
        "  WHEN 'task_created' THEN jsonb_build_object('taskName', t.name) "
        "  ELSE jsonb_build_object('taskName', t.name, 'fromId', NULL, 'from', NULL, 'toId', u.id::text, 'to', u.full_name) END "
        'FROM tasks t JOIN users u ON u.id = t.assignee_id '
        "CROSS JOIN (VALUES ('task_created'), ('task_assigned')) e(type) "
        'ORDER BY t.id, e.type DESC',
      );
      await sql(
        tx,
        'WITH c AS ('
        "  INSERT INTO comments (task_id, author_id, text) SELECT id, assignee_id, 'Seeded comment' FROM tasks ORDER BY id "
        '  RETURNING id, task_id'
        ') INSERT INTO activities (project_id, task_id, actor_id, type, details) '
        "SELECT t.project_id, t.id, t.assignee_id, 'comment_added', "
        "  jsonb_build_object('taskName', t.name, 'commentId', c.id::text, 'text', 'Seeded comment') "
        'FROM c JOIN tasks t ON t.id = c.task_id ORDER BY c.id',
      );
      return inserted.affectedRows;
    });
    stdout.writeln('Seeded 2 roles, ${userCount + 1} users, $projectCount projects, $taskCount tasks.');
    stdout.writeln('Admin: $adminEmail; load users: ${loadUserEmail(0)}..${loadUserEmail(userCount - 1)}.');
  } finally {
    await pool.close();
  }
}

Map<String, Object?> _user(ObjectId id, String email, String name, String hash, ObjectId roleId) => {
  '_id': id,
  'email': email,
  'password': hash,
  'full_name': name,
  'avatar': null,
  'roleId': roleId.oid,
};

Map<String, Object> _role(ObjectId id, String name, {required bool isAdmin}) => {
  '_id': id,
  'name': name,
  'isAdmin': isAdmin,
  for (final permission in _permissions) permission: isAdmin || _memberMay(permission),
};
