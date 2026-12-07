import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import '../bin/middlewares/check_authorization.dart';
import '../bin/middlewares/error_middleware.dart';
import '../bin/middlewares/headers_middleware.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';
import '../bin/utils/error_handler.dart';
import '../bin/utils/jwt_provider.dart';
import '../bin/utils/request_body.dart';

Request _get(String path, {Map<String, String>? headers}) =>
    Request('GET', Uri.parse('http://localhost$path'), headers: headers);

Future<Map<String, dynamic>> _body(Response response) async =>
    json.decode(await response.readAsString()) as Map<String, dynamic>;

void main() {
  group('JwtProvider', () {
    final jwt = JwtProvider('secret');

    test('verifies its own tokens', () {
      final token = jwt.issue(userId: 'u1', roleId: 'r1');
      expect(jwt.verify(token), (userId: 'u1', roleId: 'r1'));
    });

    test('rejects tokens signed with another secret', () {
      final token = JwtProvider('other').issue(userId: 'u1', roleId: 'r1');
      expect(jwt.verify(token), isNull);
    });

    test('rejects garbage', () {
      expect(jwt.verify('not-a-token'), isNull);
    });
  });

  group('checkAuthorization', () {
    final jwt = JwtProvider('secret');
    final handler = checkAuthorization(jwt)(
      (request) => Response.ok('${request.context['userId']}:${request.context['roleId']}'),
    );

    test('returns 401 without a bearer token', () async {
      final response = await handler(_get('/me'));
      expect(response.statusCode, 401);
      expect((await _body(response))['statusCode'], 401);
    });

    test('returns 401 for an invalid token', () async {
      final response = await handler(_get('/me', headers: {'Authorization': 'Bearer nope'}));
      expect(response.statusCode, 401);
    });

    test('passes token claims to the handler', () async {
      final token = jwt.issue(userId: 'u1', roleId: 'r1');
      final response = await handler(_get('/me', headers: {'Authorization': 'Bearer $token'}));
      expect(response.statusCode, 200);
      expect(await response.readAsString(), 'u1:r1');
    });
  });

  group('ErrorHandler', () {
    final cases = <Object, int>{
      const FormatException('bad'): 400,
      ArgumentError('bad id'): 400,
      const LoginException(): 401,
      const UnauthorizedException(): 403,
      const NotFoundException(): 404,
      const UserExistsException(): 409,
      UnimplementedError(): 501,
      StateError('db password=secret'): 500,
    };

    cases.forEach((error, status) {
      test('maps ${error.runtimeType} to $status', () async {
        final response = ErrorHandler.handle(error);
        expect(response.statusCode, status);
        expect((await _body(response))['statusCode'], status);
      });
    });

    test('does not leak internal error details', () async {
      final response = ErrorHandler.handle(StateError('db password=secret'));
      expect(await response.readAsString(), isNot(contains('secret')));
    });
  });

  test('errorHandlingMiddleware converts thrown errors to responses', () async {
    final handler = errorHandlingMiddleware()((_) => throw const NotFoundException());
    final response = await handler(_get('/tasks/1'));
    expect(response.statusCode, 404);
  });

  group('cors', () {
    final handler = cors()((_) => Response.ok('ok'));

    test('answers preflight without reaching the handler', () async {
      final response = await handler(Request('OPTIONS', Uri.parse('http://localhost/tasks')));
      expect(response.statusCode, 204);
      expect(response.headers['access-control-allow-headers'], contains('Authorization'));
    });

    test('adds CORS headers to regular responses', () async {
      final response = await handler(_get('/'));
      expect(response.headers['access-control-allow-origin'], '*');
    });
  });

  group('readJson', () {
    Request post(String body) => Request('POST', Uri.parse('http://localhost/login'), body: body);

    test('decodes a valid object', () async {
      final model = await readJson(post('{"email":"a@b.c","password":"p"}'), LoginRequest.fromJson);
      expect(model.email, 'a@b.c');
    });

    test('rejects non-object bodies', () {
      expect(readJson(post('[]'), LoginRequest.fromJson), throwsFormatException);
    });

    test('rejects bodies with missing fields', () {
      expect(readJson(post('{"email":"a@b.c"}'), LoginRequest.fromJson), throwsFormatException);
    });

    test('rejects malformed JSON', () {
      expect(readJson(post('{'), LoginRequest.fromJson), throwsFormatException);
    });
  });
}
