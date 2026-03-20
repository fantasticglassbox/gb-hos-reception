import 'package:flutter/foundation.dart';

import '../models/session.dart';
import 'auth_api.dart';
import 'device_info_service.dart';
import 'notification_service.dart';
import 'reception_api.dart';
import 'session_store.dart';

class AuthController extends ChangeNotifier {
  AuthController(
      {AuthApi? api, SessionStore? store, ReceptionApi? receptionApi})
      : _api = api ?? AuthApi(),
        _store = store ?? SessionStore() {
    _receptionApi = receptionApi ??
        ReceptionApi(
          store: _store,
          onUnauthorized: _handleUnauthorized,
        );
  }

  final AuthApi _api;
  final SessionStore _store;
  late ReceptionApi _receptionApi;

  Session? _session;
  bool _loading = true;

  Session? get session => _session;
  bool get isLoggedIn => _session != null;
  bool get isLoading => _loading;

  Future<void> load() async {
    _loading = true;
    notifyListeners();

    _session = await _store.read();

    // Update ReceptionApi with logout callback and same store
    _receptionApi = ReceptionApi(
      store: _store,
      onUnauthorized: _handleUnauthorized,
    );

    // Register FCM token if we have a session with hotel
    if (_session != null && _session!.hotelId != null) {
      _registerFcmToken(_session!.hotelId!);
    }

    _loading = false;
    notifyListeners();
  }

  void _handleUnauthorized() {
    logout();
  }

  Future<void> login(String email, String password) async {
    final session = await _api.login(email: email, password: password);
    await _store.write(session);
    _session = session;
    notifyListeners();

    // Register FCM token after login
    if (session.hotelId != null) {
      _registerFcmToken(session.hotelId!);
    }
  }

  Future<void> _registerFcmToken(int hotelId) async {
    try {
      final fcmToken = await NotificationService().getToken();
      if (fcmToken != null) {
        // Get device info including UUID for unique device identification
        final deviceInfo = await DeviceInfoService().getDeviceInfo();
        await _receptionApi.registerReceptionDevice(
          fcmToken: fcmToken,
          uuid: deviceInfo.deviceId,
          deviceName: deviceInfo.displayName,
          deviceType: deviceInfo.deviceType,
          manufacturer: deviceInfo.manufacturer,
          model: deviceInfo.model,
          brand: deviceInfo.brand,
        );
        debugPrint('Reception FCM token registered for hotel $hotelId on device ${deviceInfo.deviceId}');
      }
    } catch (e) {
      debugPrint('Failed to register FCM token: $e');
    }
  }

  Future<void> logout() async {
    await _store.clear();
    _session = null;
    notifyListeners();
  }
}
