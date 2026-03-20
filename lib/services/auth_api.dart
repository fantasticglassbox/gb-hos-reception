import 'dart:convert';
import 'dart:async';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/session.dart';

class AuthApi {
  AuthApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl => AppConfig.instance.apiUrl;

  Future<Session> login(
      {required String email, required String password}) async {
    final uri = Uri.parse('$_baseUrl/login');

    http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw Exception('Login timed out. Check server / network.');
    }

    if (res.statusCode != 200) {
      String msg = 'Login failed (${res.statusCode})';
      try {
        final body = jsonDecode(res.body);
        if (body is Map<String, dynamic> && body['error'] != null) {
          msg = body['error'].toString();
        }
      } catch (_) {}
      throw Exception(msg);
    }

    final json = jsonDecode(res.body);
    if (json is! Map<String, dynamic>) {
      throw Exception('Invalid login response');
    }

    final session = Session.fromJson(json);
    if (session.token.isEmpty) {
      throw Exception('Login returned empty token');
    }
    return session;
  }
}
