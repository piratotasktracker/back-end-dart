import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../validator_interface.dart';

class TaskValidator extends IValidator<TaskRequest>{
  
  @override
  (bool, ApiMessage?) validateTyped(TaskRequest data) {
    Map<String, dynamic> messageMap = {};
    if(data.name.isEmpty){
      messageMap["name"] = "Can not be empty";
    }
    if(data.projectId.isEmpty){
      messageMap["projectId"] = "Can not be empty";
    }
    return messageMap.isEmpty ? (true, null) : throw FormatException(messageMap.toString());
  }

}
