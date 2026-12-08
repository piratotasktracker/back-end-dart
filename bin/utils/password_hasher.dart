import 'dart:isolate';

import 'package:bcrypt/bcrypt.dart';

/// BCrypt is CPU-bound by design; running it on the request isolate would
/// stall every other request it serves.
class PasswordHasher {
  static Future<String> hash(String password) =>
      Isolate.run(() => BCrypt.hashpw(password, BCrypt.gensalt()));

  static Future<bool> verify(String password, String hash) =>
      Isolate.run(() => BCrypt.checkpw(password, hash));
}
