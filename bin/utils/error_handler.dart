import 'dart:convert';

import 'package:shelf/shelf.dart';

import 'package:task_tracker_shared/task_tracker_shared.dart';

class ErrorHandler {
  /// Maps an error to a response. Internal details never reach the client.
  static Response handle(Object error) {
    return switch (error) {
      FormatException(:final message) =>
        _json(400, 'Bad request: ${message.isEmpty ? 'wrong format or id' : message}'),
      ArgumentError() => _json(400, 'Bad request: wrong format or id'),
      LoginException(:final message) => _json(401, message),
      UnauthorizedException(:final message) => _json(403, message),
      NotFoundException(:final message) => _json(404, message),
      UserExistsException(:final message) || ConflictException(:final message) => _json(409, message),
      UnimplementedError() => _json(501, 'Not implemented for the configured database'),
      _ => _json(500, 'Internal server error'),
    };
  }

  static Response _json(int statusCode, String message) => Response(
        statusCode,
        body: jsonEncode(ApiMessage(result: message, statusCode: statusCode).toJson()),
      );
}

class UnauthorizedException implements Exception {
  final String message;
  const UnauthorizedException([this.message = 'Permission denied']);
}

class NotFoundException implements Exception {
  final String message;
  const NotFoundException([this.message = 'Resource not found']);
}

class LoginException implements Exception {
  final String message;
  const LoginException([this.message = 'Incorrect login or password']);
}

class UserExistsException implements Exception {
  final String message;
  const UserExistsException([this.message = 'User exists']);
}

class ConflictException implements Exception {
  final String message;
  const ConflictException([this.message = 'Conflict']);
}
