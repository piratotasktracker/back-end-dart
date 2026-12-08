import 'package:shelf/shelf.dart';

const _corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Origin, Content-Type, Authorization',
};

/// Answers CORS preflight requests before they reach the router.
Middleware cors() {
  return (Handler handler) {
    return (Request request) async {
      if (request.method == 'OPTIONS') {
        return Response(204, headers: _corsHeaders);
      }
      final response = await handler(request);
      return response.change(headers: _corsHeaders);
    };
  };
}

Middleware addContentType(String contentType) {
  return (Handler handler) {
    return (Request request) async {
      final response = await handler(request);
      return response.change(headers: {'Content-Type': '$contentType; charset=utf-8'});
    };
  };
}
