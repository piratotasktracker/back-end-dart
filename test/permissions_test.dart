import 'package:test/test.dart';

import '../bin/models/role_model.dart';
import '../bin/utils/error_handler.dart';
import '../bin/utils/permission_check_mixin.dart';
import '../bin/utils/permission_level.dart';
import '../bin/utils/role_cache.dart';

class _Checker with PermissionCheckMixin {}

RoleRequest _role({bool isAdmin = false, bool canGetTasks = false}) => RoleRequest(
      name: 'role',
      isAdmin: isAdmin,
      canCreateProjects: false,
      canUpdateProjects: false,
      canDeleteProjects: false,
      canGetProjects: false,
      canCreateTasks: false,
      canUpdateTasks: false,
      canDeleteTasks: false,
      canGetTasks: canGetTasks,
      canUpdateUsers: false,
      canDeleteUsers: false,
      canGetUsers: false,
      canCreateRoles: false,
      canUpdateRoles: false,
      canDeleteRoles: false,
      canGetRoles: false,
    );

void main() {
  group('validatePermissions', () {
    final checker = _Checker();

    test('admin bypasses every permission', () {
      expect(checker.validatePermissions(ActionPermission.values, _role(isAdmin: true)), isTrue);
    });

    test('granted permission passes without bypass', () {
      expect(checker.validatePermissions([ActionPermission.canGetTasks], _role(canGetTasks: true)), isFalse);
    });

    test('missing permission is forbidden', () {
      expect(
        () => checker.validatePermissions(
          [ActionPermission.canGetTasks, ActionPermission.canDeleteTasks],
          _role(canGetTasks: true),
        ),
        throwsA(isA<UnauthorizedException>()),
      );
    });
  });

  group('RoleCache', () {
    late DateTime now;
    late RoleCache cache;
    late int loads;

    Future<IRoleModel?> load() async {
      loads++;
      return _role();
    }

    setUp(() {
      now = DateTime(2026);
      loads = 0;
      cache = RoleCache(ttl: const Duration(seconds: 30), clock: () => now);
    });

    test('serves cached role within ttl', () async {
      await cache.get('r1', load);
      now = now.add(const Duration(seconds: 29));
      await cache.get('r1', load);
      expect(loads, 1);
    });

    test('reloads after ttl', () async {
      await cache.get('r1', load);
      now = now.add(const Duration(seconds: 31));
      await cache.get('r1', load);
      expect(loads, 2);
    });

    test('reloads after invalidation', () async {
      await cache.get('r1', load);
      cache.invalidate('r1');
      await cache.get('r1', load);
      expect(loads, 2);
    });

    test('does not cache missing roles', () async {
      await cache.get('r1', () async {
        loads++;
        return null;
      });
      await cache.get('r1', load);
      expect(loads, 2);
    });
  });
}
