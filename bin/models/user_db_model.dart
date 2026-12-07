import 'package:json_annotation/json_annotation.dart';
import 'package:mongo_dart/mongo_dart.dart' show ObjectId;
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../utils/object_id_converter.dart';

part 'user_db_model.g.dart';

@JsonSerializable()
class UserDBMongo {
  @JsonKey(name: '_id')
  @ObjectIdConverter()
  final String id;
  final String email;
  final String? avatar;
  @JsonKey(name: 'full_name')
  final String fullName;
  final String roleId;
  final String password;

  const UserDBMongo({
    required this.id,
    required this.email,
    required this.avatar,
    required this.fullName,
    required this.roleId,
    required this.password,
  });

  User toUser() => User(id: id, email: email, fullName: fullName, avatar: avatar, roleId: roleId);

  factory UserDBMongo.fromJson(Map<String, dynamic> json) => _$UserDBMongoFromJson(json);

  Map<String, dynamic> toJson() => _$UserDBMongoToJson(this);
}
