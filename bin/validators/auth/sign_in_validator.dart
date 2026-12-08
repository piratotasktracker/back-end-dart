import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../utils/constants.dart';
import '../validator_interface.dart';

class SignUpValidator extends IValidator<SignUpRequest>{
  
  @override
  (bool, ApiMessage?) validateTyped(SignUpRequest data) {
    RegExp regex = RegExp(Constants.emailRegEx);
    Map<String, dynamic> messageMap = {};
    if(data.email.isEmpty || !regex.hasMatch(data.email)){
      messageMap["email"] = "Can not be empty or has non E-mail stucture";
    }
    if(data.fullName == null || data.fullName!.isEmpty){
      messageMap["full_name"] = "Can not be empty";
    }
    if(data.password.isEmpty){
      messageMap["password"]="Can not be empty";
    }
    return messageMap.isEmpty ? (true, null) : throw FormatException(messageMap.toString());  
  }

}
