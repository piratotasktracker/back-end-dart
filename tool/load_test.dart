import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:args/args.dart';

import 'seed_data.dart';

const _scenarios = <String, Map<String, int>>{
  'mixed': {
    'GET /me': 20,
    'GET /projects': 25,
    'GET /tasks/me': 35,
    'POST /tasks': 15,
    'GET /projects/:id/tasks': 5,
  },
  'read': {'GET /me': 30, 'GET /projects': 30, 'GET /tasks/me': 40},
  'activity': {'GET /activity': 70, 'GET /projects/:id/activity': 30},
  'comments': {'GET /tasks/:id/comments': 70, 'POST /tasks/:id/comments': 30},
  'login': {'POST /login': 100},
};

typedef _Config = ({
  Uri baseUrl,
  String scenario,
  int concurrency,
  int isolates,
  int users,
  Duration warmup,
  Duration duration,
});

/// Per-operation samples: latencies in microseconds and response status counts
/// (status -1 is a transport error).
typedef _Samples = Map<String, ({List<int> latencies, Map<int, int> statuses})>;

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('base-url', defaultsTo: 'http://localhost:8081')
    ..addOption('scenario', defaultsTo: 'mixed', allowed: _scenarios.keys)
    ..addOption('concurrency', defaultsTo: '64', help: 'Concurrent virtual users.')
    ..addOption('isolates', defaultsTo: '1', help: 'Load generator isolates.')
    ..addOption('users', defaultsTo: '50', help: 'Seeded load users to log in as.')
    ..addOption('warmup', defaultsTo: '5', help: 'Seconds excluded from results.')
    ..addOption('duration', defaultsTo: '30', help: 'Measured seconds.')
    ..addOption('out', defaultsTo: 'load-results', help: 'Directory for the JSON report.')
    ..addOption('label', help: 'Name stored with the report, e.g. "role-cache".')
    ..addOption('compare', help: 'Previous report to diff against.')
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln('Runs an HTTP load test against the task tracker API.\n${parser.usage}');
    return;
  }

  final config = (
    baseUrl: Uri.parse(args.option('base-url')!),
    scenario: args.option('scenario')!,
    concurrency: int.parse(args.option('concurrency')!),
    isolates: int.parse(args.option('isolates')!),
    users: int.parse(args.option('users')!),
    warmup: Duration(seconds: int.parse(args.option('warmup')!)),
    duration: Duration(seconds: int.parse(args.option('duration')!)),
  );

  stdout.writeln('Running "${config.scenario}" against ${config.baseUrl}: '
      '${config.concurrency} users on ${config.isolates} isolate(s), '
      '${config.warmup.inSeconds}s warmup + ${config.duration.inSeconds}s measured');

  final start = DateTime.now().add(const Duration(seconds: 1));
  final perIsolate = [
    for (var i = 0; i < config.isolates; i++)
      [for (var w = i; w < config.concurrency; w += config.isolates) w],
  ];
  final results = await Future.wait([
    for (final workerIds in perIsolate)
      Isolate.run(() => _runIsolate(config, workerIds, start.microsecondsSinceEpoch)),
  ]);

  final report = _buildReport(config, _merge(results), args.option('label'));
  _printReport(report);

  final previousPath = args.option('compare');
  if (previousPath != null) {
    _printComparison(json.decode(File(previousPath).readAsStringSync()) as Map<String, dynamic>, report);
  }

  final outDir = Directory(args.option('out')!)..createSync(recursive: true);
  final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
  final file = File('${outDir.path}/$stamp-${config.scenario}.json')
    ..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
  stdout.writeln('\nReport saved to ${file.path}');
}

Future<_Samples> _runIsolate(_Config config, List<int> workerIds, int startMicros) async {
  final client = HttpClient()
    ..maxConnectionsPerHost = workerIds.length
    ..idleTimeout = const Duration(seconds: 30);
  final samples = <String, ({List<int> latencies, Map<int, int> statuses})>{};
  final measureFrom = DateTime.fromMicrosecondsSinceEpoch(startMicros).add(config.warmup);
  final end = measureFrom.add(config.duration);
  try {
    await Future.wait([
      for (final id in workerIds) _VirtualUser(id, config, client).run(measureFrom, end, samples),
    ]);
  } finally {
    client.close(force: true);
  }
  return samples;
}

class _VirtualUser {
  _VirtualUser(this.id, this.config, this.client) : _random = Random(id);

  final int id;
  final _Config config;
  final HttpClient client;
  final Random _random;

  late final String _email = loadUserEmail(id % config.users);
  String? _token;
  String? _userId;
  List<String> _projectIds = const [];
  List<String> _taskIds = const [];

  Future<void> run(DateTime measureFrom, DateTime end, _Samples samples) async {
    final operations = _scenarios[config.scenario]!;
    final totalWeight = operations.values.reduce((a, b) => a + b);
    if (config.scenario != 'login') {
      await _prepare();
    }
    while (DateTime.now().isBefore(end)) {
      final operation = _pick(operations, totalWeight);
      final stopwatch = Stopwatch()..start();
      int status;
      try {
        status = await _execute(operation);
      } on Object {
        status = -1;
      }
      stopwatch.stop();
      if (DateTime.now().isAfter(measureFrom)) {
        final entry = samples.putIfAbsent(operation, () => (latencies: <int>[], statuses: <int, int>{}));
        entry.latencies.add(stopwatch.elapsedMicroseconds);
        entry.statuses.update(status, (count) => count + 1, ifAbsent: () => 1);
      }
    }
  }

  Future<void> _prepare() async {
    final (loginStatus, loginBody) = await _request('POST', '/login',
        body: {'email': _email, 'password': loadUserPassword});
    if (loginStatus != 200) {
      throw StateError('Login failed for $_email with $loginStatus; is the database seeded?');
    }
    _token = (json.decode(loginBody) as Map<String, dynamic>)['token'] as String;
    final (_, me) = await _request('GET', '/me');
    _userId = (json.decode(me) as Map<String, dynamic>)['id'] as String?;
    final (_, projects) = await _request('GET', '/projects');
    _projectIds = [
      for (final project in json.decode(projects) as List<dynamic>) (project as Map<String, dynamic>)['id'] as String,
    ];
    final (_, tasks) = await _request('GET', '/tasks/me');
    _taskIds = [for (final task in json.decode(tasks) as List<dynamic>) (task as Map<String, dynamic>)['id'] as String];
  }

  String _pick(Map<String, int> operations, int totalWeight) {
    var roll = _random.nextInt(totalWeight);
    for (final MapEntry(:key, :value) in operations.entries) {
      roll -= value;
      if (roll < 0) return key;
    }
    return operations.keys.last;
  }

  String? get _randomTask => _taskIds.isEmpty ? null : _taskIds[_random.nextInt(_taskIds.length)];

  String? get _randomProject => _projectIds.isEmpty ? null : _projectIds[_random.nextInt(_projectIds.length)];

  Future<int> _execute(String operation) async {
    final (status, _) = switch (operation) {
      'GET /me' => await _request('GET', '/me'),
      'GET /projects' => await _request('GET', '/projects'),
      'GET /tasks/me' => await _request('GET', '/tasks/me'),
      'GET /projects/:id/tasks' => await _request('GET', '/projects/$_randomProject/tasks/'),
      'GET /activity' => await _request('GET', '/activity'),
      'GET /tasks/:id/comments' => await _request('GET', '/tasks/$_randomTask/comments'),
      'POST /tasks/:id/comments' => await _request('POST', '/tasks/$_randomTask/comments', body: {'text': 'Load comment'}),
      'GET /projects/:id/activity' => await _request('GET', '/projects/$_randomProject/activity'),
      'POST /tasks' => await _request('POST', '/tasks', body: {
          'name': 'Load task',
          'description': 'Created by the load test',
          'projectId': _randomProject,
          'assigneeId': _userId,
          'linkedTasks': <String>[],
        }),
      'POST /login' => await _request('POST', '/login', body: {'email': _email, 'password': loadUserPassword}),
      _ => throw ArgumentError(operation),
    };
    return status;
  }

  Future<(int, String)> _request(String method, String path, {Map<String, Object?>? body}) async {
    final request = await client.openUrl(method, config.baseUrl.resolve(path));
    if (_token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(json.encode(body));
    }
    final response = await request.close();
    return (response.statusCode, await response.transform(utf8.decoder).join());
  }
}

_Samples _merge(List<_Samples> results) {
  final merged = <String, ({List<int> latencies, Map<int, int> statuses})>{};
  for (final result in results) {
    result.forEach((operation, samples) {
      final target = merged.putIfAbsent(operation, () => (latencies: <int>[], statuses: <int, int>{}));
      target.latencies.addAll(samples.latencies);
      samples.statuses.forEach((status, count) => target.statuses.update(status, (c) => c + count, ifAbsent: () => count));
    });
  }
  return merged;
}

bool _isError(int status) => status < 200 || status >= 400;

Map<String, Object?> _stats(List<int> latencies, Map<int, int> statuses, double seconds) {
  final sorted = [...latencies]..sort();
  double ms(num micros) => (micros / 1000 * 100).round() / 100;
  double percentile(double p) => sorted.isEmpty ? 0 : ms(sorted[min(sorted.length - 1, (p * sorted.length).floor())]);
  final errors = statuses.entries.where((e) => _isError(e.key)).fold(0, (sum, e) => sum + e.value);
  return {
    'requests': sorted.length,
    'rps': (sorted.length / seconds * 10).round() / 10,
    'errors': errors,
    'errorRate': sorted.isEmpty ? 0 : (errors / sorted.length * 10000).round() / 10000,
    'meanMs': sorted.isEmpty ? 0 : ms(sorted.reduce((a, b) => a + b) / sorted.length),
    'p50Ms': percentile(0.50),
    'p90Ms': percentile(0.90),
    'p95Ms': percentile(0.95),
    'p99Ms': percentile(0.99),
    'maxMs': sorted.isEmpty ? 0 : ms(sorted.last),
    'statuses': {for (final e in statuses.entries) '${e.key}': e.value},
  };
}

Map<String, Object?> _buildReport(_Config config, _Samples samples, String? label) {
  final seconds = config.duration.inMicroseconds / Duration.microsecondsPerSecond;
  final allLatencies = [for (final s in samples.values) ...s.latencies];
  final allStatuses = <int, int>{};
  for (final s in samples.values) {
    s.statuses.forEach((status, count) => allStatuses.update(status, (c) => c + count, ifAbsent: () => count));
  }
  final git = Process.runSync('git', ['rev-parse', '--short', 'HEAD']);
  return {
    'timestamp': DateTime.now().toIso8601String(),
    'label': label,
    'gitSha': git.exitCode == 0 ? (git.stdout as String).trim() : null,
    'config': {
      'baseUrl': '${config.baseUrl}',
      'scenario': config.scenario,
      'concurrency': config.concurrency,
      'generatorIsolates': config.isolates,
      'users': config.users,
      'warmupSeconds': config.warmup.inSeconds,
      'durationSeconds': config.duration.inSeconds,
    },
    'total': _stats(allLatencies, allStatuses, seconds),
    'operations': {
      for (final MapEntry(:key, :value) in samples.entries) key: _stats(value.latencies, value.statuses, seconds),
    },
  };
}

void _printReport(Map<String, Object?> report) {
  final rows = <(String, Map<String, dynamic>)>[
    for (final MapEntry(:key, :value) in (report['operations'] as Map<String, Object?>).entries)
      (key, value as Map<String, dynamic>),
    ('TOTAL', report['total'] as Map<String, dynamic>),
  ];
  stdout.writeln('\n${'operation'.padRight(26)}${'req'.padLeft(9)}${'rps'.padLeft(9)}'
      '${'p50'.padLeft(9)}${'p95'.padLeft(9)}${'p99'.padLeft(9)}${'max'.padLeft(9)}${'err%'.padLeft(8)}');
  for (final (name, s) in rows) {
    stdout.writeln('${name.padRight(26)}${'${s['requests']}'.padLeft(9)}${'${s['rps']}'.padLeft(9)}'
        '${'${s['p50Ms']}'.padLeft(9)}${'${s['p95Ms']}'.padLeft(9)}${'${s['p99Ms']}'.padLeft(9)}'
        '${'${s['maxMs']}'.padLeft(9)}${((s['errorRate'] as num) * 100).toStringAsFixed(2).padLeft(8)}');
  }
  final total = report['total'] as Map<String, dynamic>;
  final statuses = total['statuses'] as Map<String, dynamic>;
  stdout.writeln('Latencies in ms. Statuses: ${statuses.entries.map((e) => '${e.key}=${e.value}').join(', ')}');
}

void _printComparison(Map<String, dynamic> previous, Map<String, Object?> current) {
  String delta(num before, num after) =>
      before == 0 ? 'n/a' : '${after >= before ? '+' : ''}${((after - before) / before * 100).toStringAsFixed(1)}%';
  stdout.writeln('\nCompared with ${previous['label'] ?? previous['timestamp']} (${previous['gitSha']}):');
  final previousOps = {...previous['operations'] as Map<String, dynamic>, 'TOTAL': previous['total']};
  final currentOps = {...current['operations'] as Map<String, Object?>, 'TOTAL': current['total']};
  for (final MapEntry(:key, :value) in currentOps.entries) {
    final before = previousOps[key] as Map<String, dynamic>?;
    if (before == null) continue;
    final after = value as Map<String, dynamic>;
    stdout.writeln('${key.padRight(26)} rps ${delta(before['rps'] as num, after['rps'] as num).padLeft(8)}'
        '   p95 ${delta(before['p95Ms'] as num, after['p95Ms'] as num).padLeft(8)}'
        '   p99 ${delta(before['p99Ms'] as num, after['p99Ms'] as num).padLeft(8)}');
  }
}
