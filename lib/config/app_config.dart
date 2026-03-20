import 'dart:convert';

import 'package:flutter/services.dart';

class AppConfig {
  static AppConfig? _instance;
  static AppConfig get instance {
    _instance ??= AppConfig._();
    return _instance!;
  }

  AppConfig._();

  String? _apiUrl;
  String? _wsUrl;
  bool _initialized = false;

  String get apiUrl => _apiUrl ?? 'https://begu.glassbox.id/hos/prod/api';

  String get wsUrl {
    if (_wsUrl != null) return _wsUrl!;

    // Derive WebSocket URL from API URL if not explicitly set
    final api = apiUrl;
    if (api.startsWith('https://')) {
      // Replace https:// with wss:// and remove /api if present
      var base = api.replaceFirst('https://', 'wss://');
      if (base.endsWith('/api')) {
        base = base.substring(0, base.length - 4);
      } else if (base.contains('/api')) {
        base = base.replaceFirst('/api', '');
      }
      // Ensure we have /ws at the end
      if (!base.endsWith('/ws')) {
        base = base.endsWith('/') ? '${base}ws' : '$base/ws';
      }
      return base;
    }
    if (api.startsWith('http://')) {
      // Replace http:// with ws:// and remove /api if present
      var base = api.replaceFirst('http://', 'ws://');
      if (base.endsWith('/api')) {
        base = base.substring(0, base.length - 4);
      } else if (base.contains('/api')) {
        base = base.replaceFirst('/api', '');
      }
      // Ensure we have /ws at the end
      if (!base.endsWith('/ws')) {
        base = base.endsWith('/') ? '${base}ws' : '$base/ws';
      }
      return base;
    }
    return 'wss://begu.glassbox.id/hos/prod/ws';
  }

  Future<void> load() async {
    if (_initialized) return;

    try {
      final configString =
          await rootBundle.loadString('lib/config/config.json');
      final config = jsonDecode(configString) as Map<String, dynamic>;

      _apiUrl = config['apiUrl'] as String?;
      _wsUrl = config['wsUrl'] as String?;
      _initialized = true;
    } catch (_) {
      // Fallback to defaults
      _apiUrl = 'https://begu.glassbox.id/hos/prod/api';
      _initialized = true;
    }
  }
}
