import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../utils/request_body.dart';
import '../../data/auth/login_repository.dart';
import '../../data/repository_interface.dart';
import '../../models/login_model.dart';
import '../../db_connection.dart';
import '../../utils/jwt_provider.dart';
import '../../utils/permission_level.dart';
import '../handler_interface.dart';
import '../../validators/auth/login_validator.dart';
import '../../validators/validator_interface.dart';

class Login implements IPostHandler{
  Login(this.jwt);

  final JwtProvider jwt;

  @override
  Future<Response> rootHandler(Request req, DBConnection connection) async{
    final credentials = await readJson(req, LoginModel.fromJson);
    validator.validate(credentials);
    final result = await repository.interact(connection: connection, credentials: credentials, params: req, isBypassed: false);
    return Response.ok(json.encode({'token': result.$2}));
  }
  
  @override
  List<ActionPermission> get permissionsList => [];
  
  @override
  IValidator validator = LoginValidator();

  @override
  IRepository<DBConnection, LoginModel> get repository => LoginRepository(jwt);

  @override
  Handler handler({required DBConnection connection}) {
    return (Request req) => rootHandler(req, connection);
  }

}