import 'dart:io';

import 'package:args/args.dart';
import 'package:bcrypt/bcrypt.dart';
import 'package:mongo_dart/mongo_dart.dart';

import 'seed_data.dart';

const _localHosts = {'localhost', '127.0.0.1', '::1', 'mongo'};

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
    stdout.writeln('Seeds a MongoDB database with roles, users, projects and tasks.\n${parser.usage}');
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

  final db = Db(uri);
  await db.open();
  try {
    if (args.flag('reset')) {
      for (final name in ['users', 'roles', 'projects', 'tasks']) {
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
    await roles.insertMany([
      _role(adminRoleId, 'Admin', isAdmin: true),
      _role(memberRoleId, 'Member', isAdmin: false),
    ]);

    // Hash once: bcrypt is deliberately slow and every load user shares a password.
    final loadHash = BCrypt.hashpw(loadUserPassword, BCrypt.gensalt());
    final adminId = ObjectId();
    final loadIds = List.generate(userCount, (_) => ObjectId());
    await users.insertMany([
      _user(adminId, adminEmail, 'Admin', BCrypt.hashpw(adminPassword, BCrypt.gensalt()), adminRoleId),
      for (var i = 0; i < userCount; i++)
        _user(loadIds[i], loadUserEmail(i), 'Load User $i', loadHash, memberRoleId),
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

    stdout.writeln('Seeded 2 roles, ${userCount + 1} users, $projectCount projects, ${taskDocs.length} tasks.');
    stdout.writeln('Admin: $adminEmail; load users: ${loadUserEmail(0)}..${loadUserEmail(userCount - 1)}.');
  } finally {
    await db.close();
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
      for (final permission in [
        'canCreateProjects', 'canUpdateProjects', 'canDeleteProjects', 'canGetProjects',
        'canCreateTasks', 'canUpdateTasks', 'canDeleteTasks', 'canGetTasks',
        'canUpdateUsers', 'canDeleteUsers', 'canGetUsers',
        'canCreateRoles', 'canUpdateRoles', 'canDeleteRoles', 'canGetRoles',
      ])
        permission: isAdmin || !permission.contains('Roles') && !permission.startsWith('canDelete'),
    };
