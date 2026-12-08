import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../../utils/constants.dart';
import '../validator_interface.dart';

class LoginValidator extends IValidator<LoginRequest>{
  
  @override
  (bool, ApiMessage?) validateTyped(LoginRequest data) {
    RegExp regex = RegExp(Constants.emailRegEx);
    Map<String, dynamic> messageMap = {};
    if(data.email.isEmpty || !regex.hasMatch(data.email)){
      messageMap["email"] = "Can not be empty or has non E-mail stucture";
    }
    if(data.password.isEmpty){
      messageMap["password"]="Can not be empty";
    }
    return messageMap.isEmpty ? (true, null) : throw FormatException(messageMap.toString());
  }

}
