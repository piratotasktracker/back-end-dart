import 'package:task_tracker_shared/task_tracker_shared.dart';

abstract class IValidator<T> {
  (bool, ApiMessage?) validate(dynamic data) {
    if (data is! T) {
      return (
        false,
        throw FormatException('Bad request: Invalid data type')
      );
    }
    return validateTyped(data);
  }

  (bool, ApiMessage?) validateTyped(T data);
}
