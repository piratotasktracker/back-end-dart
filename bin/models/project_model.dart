import 'package:json_annotation/json_annotation.dart';
import 'package:mongo_dart/mongo_dart.dart' show ObjectId;
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../utils/object_id_converter.dart';

part 'project_model.g.dart';

@JsonSerializable()
class ProjectDBMongo {
  @JsonKey(name: '_id')
  @ObjectIdConverter()
  final String id;
  final String name;
  final String description;
  @JsonKey(name: 'created_at')
  final String createdAt;
  @JsonKey(name: 'updated_at')
  final String updatedAt;
  final List<String> teamMembers;

  const ProjectDBMongo({
    required this.id,
    required this.name,
    this.description = '',
    required this.createdAt,
    required this.updatedAt,
    required this.teamMembers,
  });

  Project toProject(List<User> members) => Project(
        id: id,
        name: name,
        description: description,
        createdAt: createdAt,
        updatedAt: updatedAt,
        teamMembers: members,
      );

  factory ProjectDBMongo.fromJson(Map<String, dynamic> json) => _$ProjectDBMongoFromJson(json);

  Map<String, dynamic> toJson() => _$ProjectDBMongoToJson(this);
}

extension ProjectRequestDocument on ProjectRequest {
  Map<String, dynamic> mongoCreate(String now) => {...toJson(), 'created_at': now, 'updated_at': now};

  Map<String, dynamic> mongoUpdate(String now) => {...toJson(), 'updated_at': now};
}
