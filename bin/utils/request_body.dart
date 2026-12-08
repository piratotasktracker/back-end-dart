import 'dart:convert';

import 'package:shelf/shelf.dart';

/// Decodes a JSON object body; malformed or mistyped input becomes a 400.
Future<T> readJson<T>(Request request, T Function(Map<String, dynamic> body) fromJson) async {
  final decoded = json.decode(await request.readAsString());
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Expected a JSON object');
  }
  try {
    return fromJson(decoded);
  } on TypeError {
    throw const FormatException('Invalid request body');
  }
}
