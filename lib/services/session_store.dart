import 'package:shared_preferences/shared_preferences.dart';

import '../models/session.dart';

class SessionStore {
  static const _kToken = 'auth_token';
  static const _kRole = 'auth_role';
  static const _kHotelId = 'auth_hotel_id';
  static const _kName = 'auth_name';

  Future<Session?> read() async {
    final sp = await SharedPreferences.getInstance();
    final token = sp.getString(_kToken) ?? '';
    if (token.isEmpty) return null;

    final role = sp.getString(_kRole) ?? '';
    final hotelId = sp.getInt(_kHotelId);
    final name = sp.getString(_kName);
    return Session(token: token, role: role, hotelId: hotelId, name: name);
  }

  Future<void> write(Session session) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kToken, session.token);
    await sp.setString(_kRole, session.role);
    if (session.hotelId != null) {
      await sp.setInt(_kHotelId, session.hotelId!);
    } else {
      await sp.remove(_kHotelId);
    }
    if (session.name != null) {
      await sp.setString(_kName, session.name!);
    } else {
      await sp.remove(_kName);
    }
  }

  Future<void> clear() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kToken);
    await sp.remove(_kRole);
    await sp.remove(_kHotelId);
    await sp.remove(_kName);
  }
}
