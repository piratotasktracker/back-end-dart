import '../models/role_model.dart';

/// Per-isolate role cache for permission checks on the request hot path.
///
/// Invalidation only reaches the isolate that changed the role, so other
/// isolates may serve a stale role for up to [ttl].
class RoleCache {
  RoleCache({this.ttl = const Duration(seconds: 30), DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  static final RoleCache instance = RoleCache();

  final Duration ttl;
  final DateTime Function() _clock;
  final Map<String, ({IRoleModel role, DateTime expiresAt})> _entries = {};

  Future<IRoleModel?> get(String roleId, Future<IRoleModel?> Function() load) async {
    final cached = _entries[roleId];
    if (cached != null && _clock().isBefore(cached.expiresAt)) {
      return cached.role;
    }
    final role = await load();
    if (role == null) {
      _entries.remove(roleId);
    } else {
      _entries[roleId] = (role: role, expiresAt: _clock().add(ttl));
    }
    return role;
  }

  void invalidate(String roleId) => _entries.remove(roleId);
}
