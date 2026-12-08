import 'package:task_tracker_shared/task_tracker_shared.dart';

import '../validator_interface.dart';

class CommentValidator extends IValidator<CommentRequest> {
  @override
  (bool, ApiMessage?) validateTyped(CommentRequest data) {
    if (data.text.trim().isEmpty) {
      throw const FormatException('text: Can not be empty');
    }
    if (data.text.length > CommentRequest.maxLength) {
      throw const FormatException('text: At most ${CommentRequest.maxLength} characters');
    }
    return (true, null);
  }
}
