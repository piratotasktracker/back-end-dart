import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import '../data/support/postgres_support.dart';
import '../db_connection.dart';
import '../models/role_model.dart';
import 'error_handler.dart';
import 'permission_level.dart';
import 'role_cache.dart';

mixin PermissionCheckMixin {
  /// Throws [UnauthorizedException] when the caller's role lacks a permission.
  /// Returns true for admins, whose queries are not scoped to their own data.
  Future<bool> checkPermissions({
    required List<ActionPermission> permissionsList,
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

  Future<IRoleModel?> _loadRole(DBConnection connection, String roleId) async {
    return switch (connection) {
      MongoConnection() => await connection.roles
          .findOne(where.eq('_id', ObjectId.fromHexString(roleId)))
          .then((raw) => raw == null ? null : RoleMongoModel.fromJson(raw)),
      PostgreConnection() => await connection.db
          .query('SELECT * FROM roles WHERE id = @id', {'id': parseId(roleId)})
          .then((rows) => rows.isEmpty ? null : RolePostgreModel.fromJson(rows.first.toColumnMap())),
      _ => throw UnimplementedError(),
    };
  }

  bool validatePermissions(List<ActionPermission> permissionsList, IRoleModel role) {
    if (role.isAdmin) {
      return true;
    }
    for (final permission in permissionsList) {
      if (!_isGranted(permission, role)) {
        throw const UnauthorizedException('Access forbidden');
      }
    }
    return false;
  }

  bool _isGranted(ActionPermission permission, IRoleModel role) => switch (permission) {
        ActionPermission.canCreateProjects => role.canCreateProjects,
        ActionPermission.canUpdateProjects => role.canUpdateProjects,
        ActionPermission.canDeleteProjects => role.canDeleteProjects,
        ActionPermission.canGetProjects => role.canGetProjects,
        ActionPermission.canCreateTasks => role.canCreateTasks,
        ActionPermission.canUpdateTasks => role.canUpdateTasks,
        ActionPermission.canDeleteTasks => role.canDeleteTasks,
        ActionPermission.canGetTasks => role.canGetTasks,
        ActionPermission.canUpdateUsers => role.canUpdateUsers,
        ActionPermission.canDeleteUsers => role.canDeleteUsers,
        ActionPermission.canGetUsers => role.canGetUsers,
        ActionPermission.canCreateRoles => role.canCreateRoles,
        ActionPermission.canUpdateRoles => role.canUpdateRoles,
        ActionPermission.canDeleteRoles => role.canDeleteRoles,
        ActionPermission.canGetRoles => role.canGetRoles,
      };
}
