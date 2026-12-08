import 'package:json_annotation/json_annotation.dart';
import 'package:mongo_dart/mongo_dart.dart' show ObjectId;
import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../utils/object_id_converter.dart';

part 'task_model.g.dart';

@JsonSerializable()
class TaskDBMongo {
  @JsonKey(name: '_id')
  @ObjectIdConverter()
  final String id;
  final String name;
  final String description;
  final String? status;
  final String projectId;
  final String createdById;
  final String? assigneeId;
  @JsonKey(name: 'created_at')
  final String createdAt;
  @JsonKey(name: 'updated_at')
  final String updatedAt;
  final List<String> linkedTasks;

  const TaskDBMongo({
    required this.id,
    required this.name,
    this.description = '',
    this.status,
    required this.projectId,
    required this.createdById,
    this.assigneeId,
    required this.createdAt,
    required this.updatedAt,
    this.linkedTasks = const [],
  });

  TaskSummary toSummary() => TaskSummary(
        id: id,
        name: name,
        description: description,
        status: status,
        projectId: projectId,
        createdById: createdById,
        assigneeId: assigneeId,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  Task toTask({required User createdBy, User? assignee, List<TaskSummary> linked = const []}) => Task(
        id: id,
        name: name,
        description: description,
        status: status,
        projectId: projectId,
        createdById: createdById,
        assigneeId: assigneeId,
        createdAt: createdAt,
        updatedAt: updatedAt,
        createdBy: createdBy,
        assignee: assignee,
        linkedTasks: linked,
      );

  factory TaskDBMongo.fromJson(Map<String, dynamic> json) => _$TaskDBMongoFromJson(json);

  Map<String, dynamic> toJson() => _$TaskDBMongoToJson(this);
}

extension TaskRequestDocument on TaskRequest {
  Map<String, dynamic> mongoCreate({required String createdById, required String now}) =>
      {...toJson(), 'createdById': createdById, 'created_at': now, 'updated_at': now};

  Map<String, dynamic> mongoUpdate(String now) => {...toJson(), 'updated_at': now};
}
