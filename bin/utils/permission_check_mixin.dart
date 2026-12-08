import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../data/support/postgres_support.dart';
import '../db_connection.dart';
import '../models/role_model.dart';
import 'error_handler.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import 'role_cache.dart';

mixin PermissionCheckMixin {
  /// Throws [UnauthorizedException] when the caller's role lacks a permission.
  /// Returns true for admins, whose queries are not scoped to their own data.
  Future<bool> checkPermissions({
    required List<Permission> permissionsList,
    required DBConnection connection,
    required Request params,
  }) async {
    if (permissionsList.isEmpty) {
      return false;
    }
    final roleId = params.context['roleId'] as String;
    final role = await RoleCache.instance.get(roleId, () => _loadRole(connection, roleId));
    if (role == null) {
      throw const NotFoundException('Role not found');
    }
    return validatePermissions(permissionsList, role);
  }

  Future<Role?> _loadRole(DBConnection connection, String roleId) async {
    return switch (connection) {
      MongoConnection() => await connection.roles
          .findOne(where.eq('_id', ObjectId.fromHexString(roleId)))
          .then((raw) => raw == null ? null : roleFromMongo(raw)),
      PostgreConnection() => await connection.db
          .query('SELECT * FROM roles WHERE id = @id', {'id': parseId(roleId)})
          .then((rows) => rows.isEmpty ? null : roleFromRow(rows.first.toColumnMap())),
      _ => throw UnimplementedError(),
    };
  }

  bool validatePermissions(List<Permission> permissionsList, Role role) {
    if (role.isAdmin) {
      return true;
    }
    if (!permissionsList.every(role.allows)) {
      throw const UnauthorizedException('Access forbidden');
    }
    return false;
  }
}
