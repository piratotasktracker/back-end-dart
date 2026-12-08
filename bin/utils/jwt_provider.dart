import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';

typedef TokenClaims = ({String userId, String roleId});

class JwtProvider {
  JwtProvider(String secret) : _key = SecretKey(secret);

  static const Duration tokenTtl = Duration(hours: 24);

  final SecretKey _key;

  String issue({required String userId, required String roleId}) {
    return JWT({'id': userId, 'roleId': roleId}).sign(_key, expiresIn: tokenTtl);
  }

  /// Returns null for an invalid, expired or malformed token.
  TokenClaims? verify(String token) {
    try {
      final payload = JWT.verify(token, _key).payload;
      if (payload case {'id': final String userId, 'roleId': final String roleId}) {
        return (userId: userId, roleId: roleId);
      }
      return null;
    } on JWTException {
      return null;
    }
  }
}
