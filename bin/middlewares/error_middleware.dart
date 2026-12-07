import 'dart:io';

import 'package:shelf/shelf.dart';

import '../utils/error_handler.dart';

Middleware errorHandlingMiddleware() {
  return (Handler handler) {
    return (Request request) async {
      try {
        return await handler(request);
      } on HijackException {
        rethrow;
      } catch (error, stackTrace) {
        final response = ErrorHandler.handle(error);
        if (response.statusCode >= 500) {
          stderr.writeln('${request.method} ${request.requestedUri.path}: $error\n$stackTrace');
        }
        return response;
      }
    };
  };
}
