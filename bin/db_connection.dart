import 'package:mongo_dart/mongo_dart.dart';
import 'package:postgres/postgres.dart';

abstract class DBConnection<T>{
  
  late T db;
  
  Future<void> initialize({required String connectionString}) async{}

  Future<void> close() async{}

}

class MongoConnection extends DBConnection<Db>{
  MongoConnection();

  @override
  Future<void> initialize({required String connectionString}) async{
    db = Db(connectionString);
    await db.open();
    await activities.createIndex(keys: {'projectId': 1, '_id': -1});
    await comments.createIndex(keys: {'taskId': 1, '_id': 1});
  }

  @override
  Future<void> close() async{
    await db.close();
  }

  DbCollection get users => db.collection(_Collection.users);

  DbCollection get projects => db.collection(_Collection.projects);

  DbCollection get tasks => db.collection(_Collection.tasks);

  DbCollection get roles => db.collection(_Collection.roles);

  DbCollection get activities => db.collection(_Collection.activities);

  DbCollection get comments => db.collection(_Collection.comments);
  
}

class PostgreConnection extends DBConnection<Pool<void>> {
  PostgreConnection({this.poolSize = 10});

  /// Used when the connection string does not set `max_connection_count`.
  final int poolSize;

  @override
  Future<void> initialize({required String connectionString}) async {
    db = Pool.withUrl(withPoolSize(connectionString, poolSize));
    await db.execute('SELECT 1');
  }

  @override
  Future<void> close() async {
    await db.close();
  }

  static String withPoolSize(String connectionString, int poolSize) {
    final uri = Uri.parse(connectionString);
    if (uri.queryParameters.containsKey('max_connection_count')) {
      return connectionString;
    }
    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      'max_connection_count': '$poolSize',
    }).toString();
  }
}

class _Collection{
  static const String users = "users";
  static const String projects = "projects";
  static const String tasks = "tasks";
  static const String roles = "roles";
  static const String activities = "activities";
  static const String comments = "comments";
}