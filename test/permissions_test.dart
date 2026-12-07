import 'package:test/test.dart';

import '../bin/utils/error_handler.dart';
import '../bin/utils/permission_check_mixin.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../bin/utils/role_cache.dart';

class _Checker with PermissionCheckMixin {}

Role _role({bool isAdmin = false, Set<Permission> permissions = const {}}) =>
    Role(id: 'r1', name: 'role', isAdmin: isAdmin, permissions: permissions);

void main() {
  group('validatePermissions', () {
    final checker = _Checker();

    test('admin bypasses every permission', () {
      expect(checker.validatePermissions(Permission.values, _role(isAdmin: true)), isTrue);
    });

    test('granted permission passes without bypass', () {
      expect(checker.validatePermissions([Permission.canGetTasks], _role(permissions: {Permission.canGetTasks})), isFalse);
    });

    test('missing permission is forbidden', () {
      expect(
        () => checker.validatePermissions(
          [Permission.canGetTasks, Permission.canDeleteTasks],
          _role(permissions: {Permission.canGetTasks}),
        ),
        throwsA(isA<UnauthorizedException>()),
      );
    });
  });

  group('RoleCache', () {
    late DateTime now;
    late RoleCache cache;
    late int loads;

    Future<Role?> load() async {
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
