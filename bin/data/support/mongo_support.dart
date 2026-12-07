import 'package:mongo_dart/mongo_dart.dart';

import '../../db_connection.dart';
import '../../models/user_db_model.dart';

/// Loads every referenced user in one query instead of one per item.
Future<Map<String, UserResponse>> usersByIds(MongoConnection connection, Iterable<String?> ids) async {
  final unique = ids.whereType<String>().where((id) => id.isNotEmpty).toSet();
  if (unique.isEmpty) {
    return const {};
  }
  final raw = await connection.users.find(where.oneFrom('_id', unique.map(ObjectId.fromHexString).toList())).toList();
  return {
    for (final user in raw.map(UserDBMongo.fromJson)) user.id: user.toUserResponse(),
  };
}

/// Stand-in for a user that no longer exists, so one dangling reference does
/// not fail the whole list.
UserResponse missingUser(String id) =>
    UserResponse(id: id, email: '', fullName: 'Unknown user', avatar: null, roleId: '');
