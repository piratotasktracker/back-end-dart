import 'package:envied/envied.dart';

part 'env.g.dart';

/// Values are compiled in by build_runner from `.env`, falling back to the
/// build-time process environment. Regenerate after changing them.
@Envied(useConstantCase: true)
abstract final class Env {
  @EnviedField(obfuscate: true)
  static final String dbUri = _Env.dbUri;

  @EnviedField(defaultValue: 'MONGODB')
  static const String dbType = _Env.dbType;

  @EnviedField(varName: 'JWT_SECRET_KEY', obfuscate: true)
  static final String jwtSecret = _Env.jwtSecret;

  /// PostgreSQL connections per isolate, unless DB_URI sets max_connection_count.
  @EnviedField(defaultValue: 10)
  static const int dbPoolSize = _Env.dbPoolSize;

  @EnviedField(defaultValue: 8081)
  static const int port = _Env.port;

  @EnviedField(defaultValue: 0)
  static const int isolates = _Env.isolates;

  @EnviedField(defaultValue: true)
  static const bool logRequests = _Env.logRequests;
}
