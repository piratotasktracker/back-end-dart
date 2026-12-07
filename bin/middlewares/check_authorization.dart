import 'dart:convert';

import 'package:shelf/shelf.dart';

import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../utils/jwt_provider.dart';

Middleware checkAuthorization(JwtProvider jwt) {
  return (Handler handler) {
    return (Request request) async {
      final authHeader = request.headers['Authorization'];
      if (authHeader == null || !authHeader.startsWith('Bearer ')) {
        return _unauthorized('Authorization header is missing or invalid');
      }
      final claims = jwt.verify(authHeader.substring(7));
      if (claims == null) {
        return _unauthorized('Invalid or expired token');
      }
      return handler(request.change(context: {
        'userId': claims.userId,
        'roleId': claims.roleId,
      }));
    };
  };
}

Response _unauthorized(String message) => Response.unauthorized(
      json.encode(ApiMessage(result: message, statusCode: 401).toJson()),
    );
