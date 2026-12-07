import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../validator_interface.dart';

class ProjectValidator extends IValidator<ProjectRequest>{
  
  @override
  (bool, ApiMessage?) validateTyped(ProjectRequest data) {
    Map<String, dynamic> messageMap = {};
    if(data.name.isEmpty){
      messageMap["name"] = "Can not be empty";
    }
    return messageMap.isEmpty ? (true, null) : throw FormatException(messageMap.toString());
  }

}
