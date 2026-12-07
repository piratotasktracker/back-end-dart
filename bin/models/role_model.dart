import 'package:mongo_dart/mongo_dart.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

String _snake(String camel) => camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

/// Role documents store the API fields as they are, with `_id` instead of `id`.
Role roleFromMongo(Map<String, dynamic> document) =>
    Role.fromJson({...document, 'id': (document['_id'] as ObjectId).oid});

final _roleFields = ['name', 'isAdmin', for (final permission in Permission.values) permission.name];

/// Rows of the `roles` table use the snake_case form of the API field names.
Role roleFromRow(Map<String, dynamic> row) => Role.fromJson({
      for (final field in _roleFields) field: row[_snake(field)],
      'id': row['id'],
    });

/// Column values for an insert or update of the `roles` table.
Map<String, Object?> roleColumns(RoleRequest request) => {
      for (final MapEntry(:key, :value) in request.toJson().entries) _snake(key): value,
    };
