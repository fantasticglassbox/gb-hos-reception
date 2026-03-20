import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class DeviceInfo {
  final String deviceId;
  final String deviceType; // 'android' or 'ios'
  final String? manufacturer;
  final String? model;
  final String? brand; // Android only
  final String? deviceName; // iOS only

  DeviceInfo({
    required this.deviceId,
    required this.deviceType,
    this.manufacturer,
    this.model,
    this.brand,
    this.deviceName,
  });

  String get displayName {
    if (deviceType == 'android') {
      return '${manufacturer ?? brand ?? 'Unknown'} ${model ?? 'Device'}';
    } else {
      return deviceName ?? model ?? 'iOS Device';
    }
  }
}

class DeviceInfoService {
  static final DeviceInfoService _instance = DeviceInfoService._internal();
  factory DeviceInfoService() => _instance;
  DeviceInfoService._internal();

  static const String _deviceUuidKey = 'device_uuid';
  final Uuid _uuid = const Uuid();

  DeviceInfo? _cachedInfo;

  /// Get or generate a persistent device UUID
  /// This UUID is stored in SharedPreferences and persists across app reinstalls
  Future<String> _getOrCreateDeviceUuid() async {
    final prefs = await SharedPreferences.getInstance();
    String? deviceUuid = prefs.getString(_deviceUuidKey);

    if (deviceUuid == null || deviceUuid.isEmpty) {
      // Generate a new UUID v4 (random UUID)
      deviceUuid = _uuid.v4();
      await prefs.setString(_deviceUuidKey, deviceUuid);
      debugPrint('DeviceInfoService: Generated new device UUID: $deviceUuid');
    } else {
      debugPrint('DeviceInfoService: Using existing device UUID: $deviceUuid');
    }

    return deviceUuid;
  }

  /// Get device information including persistent device ID
  /// Uses a UUID stored in SharedPreferences that persists across reinstalls
  /// DeviceInfoPlus is used for device metadata (manufacturer, model, etc.)
  Future<DeviceInfo> getDeviceInfo() async {
    if (_cachedInfo != null) {
      return _cachedInfo!;
    }

    // Get or create persistent UUID
    final deviceId = await _getOrCreateDeviceUuid();
    final deviceInfoPlugin = DeviceInfoPlugin();

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfoPlugin.androidInfo;

      _cachedInfo = DeviceInfo(
        deviceId: deviceId,
        deviceType: 'android',
        manufacturer: androidInfo.manufacturer,
        model: androidInfo.model,
        brand: androidInfo.brand,
      );
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfoPlugin.iosInfo;

      _cachedInfo = DeviceInfo(
        deviceId: deviceId,
        deviceType: 'ios',
        manufacturer: 'Apple',
        model: iosInfo.model,
        deviceName: iosInfo.name,
      );
    } else {
      // Fallback for other platforms (web, desktop, etc.)
      _cachedInfo = DeviceInfo(
        deviceId: deviceId,
        deviceType: Platform.operatingSystem,
      );
    }

    debugPrint(
        'Device Info: ${_cachedInfo!.deviceId} - ${_cachedInfo!.displayName}');
    return _cachedInfo!;
  }

  /// Get just the device ID (for backward compatibility)
  Future<String> getDeviceId() async {
    final info = await getDeviceInfo();
    return info.deviceId;
  }
}
