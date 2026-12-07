import 'dart:io';
import 'dart:isolate';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart';

import 'db_connection.dart';
import 'middlewares/headers_middleware.dart';
import 'router/router.dart';
import 'utils/env.dart';
import 'utils/jwt_provider.dart';
import 'utils/swagger_handler.dart';

Future<void> main() async {
  final isolates = Env.isolates > 0 ? Env.isolates : Platform.numberOfProcessors;
  for (var i = 1; i < isolates; i++) {
    await Isolate.spawn(_serve, i, debugName: 'server-$i');
  }
  final (server, connection) = await _serve(0);
  print('Server listening on port ${server.port} with $isolates isolate(s)');

  Future<void> shutdown(ProcessSignal signal) async {
    print('Received $signal, shutting down');
    await server.close();
    await connection.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}

/// Every isolate binds the same port with `shared: true` and owns its own
/// database connection, so requests are spread across CPU cores.
Future<(HttpServer, DBConnection)> _serve(int index) async {
  final DBConnection connection = Env.dbType == 'MONGODB' ? MongoConnection() : PostgreConnection(poolSize: Env.dbPoolSize);
  await connection.initialize(connectionString: Env.dbUri);

  final router = AppRouter(connection: connection, jwt: JwtProvider(Env.jwtSecret))..initialize();
  final handler = Cascade().add(SwaggerManager.swaggerHandler).add(router.router.call).handler;

  var pipeline = const Pipeline();
  if (Env.logRequests) {
    pipeline = pipeline.addMiddleware(logRequests());
  }
  final app = pipeline
      .addMiddleware(cors())
      .addMiddleware(SwaggerManager.swaggerMiddleware)
      .addMiddleware(addContentType('application/json'))
      .addHandler(handler);

  final server = await serve(app, InternetAddress.anyIPv4, Env.port, shared: true);
  return (server, connection);
}
