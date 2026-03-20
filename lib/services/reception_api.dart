import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/device.dart';
import '../models/hotel.dart';
import '../models/order.dart';
import '../models/room.dart';
import '../models/room_checkin.dart';
import 'session_store.dart';

class ReceptionApi {
  ReceptionApi({
    http.Client? client,
    SessionStore? store,
    VoidCallback? onUnauthorized,
  })  : _client = client ?? http.Client(),
        _store = store ?? SessionStore(),
        _onUnauthorized = onUnauthorized;

  final http.Client _client;
  final SessionStore _store;
  final VoidCallback? _onUnauthorized;
  static VoidCallback? _globalOnUnauthorized;
  static const _timeout = Duration(seconds: 12);

  /// Set a global callback that will be called when any ReceptionApi instance receives a 401
  static void setGlobalUnauthorizedCallback(VoidCallback? callback) {
    _globalOnUnauthorized = callback;
  }

  String get _baseUrl => AppConfig.instance.apiUrl;

  Future<Hotel> getHotel(int id) async {
    final uri = Uri.parse('$_baseUrl/hotels/$id');
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Hotel request timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load hotel (${res.statusCode})');
    }

    final json = jsonDecode(res.body);
    if (json is! Map<String, dynamic>) {
      throw Exception('Invalid hotel response');
    }
    return Hotel.fromJson(json);
  }

  Future<List<Device>> getDevices({int? hotelId}) async {
    final uri = Uri.parse('$_baseUrl/devices').replace(
        queryParameters: hotelId != null ? {'hotel_id': '$hotelId'} : null);

    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Devices request timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load devices (${res.statusCode})');
    }

    final body = jsonDecode(res.body);
    if (body is! List) return [];
    return body.whereType<Map<String, dynamic>>().map(Device.fromJson).toList();
  }

  Future<Device> updateDevice(int id, {String? status}) async {
    final uri = Uri.parse('$_baseUrl/devices/$id');
    final payload = <String, dynamic>{};
    if (status != null) payload['status'] = status;

    http.Response res;
    try {
      res = await _client
          .put(
            uri,
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Update device timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to update device (${res.statusCode})');
    }

    final json = jsonDecode(res.body);
    if (json is Map<String, dynamic>) return Device.fromJson(json);
    throw Exception('Invalid device response');
  }

  /// Fetches orders with optional filters. When no dates are provided, backend defaults to last 7 days.
  Future<List<Order>> getOrders({
    DateTime? startDate,
    DateTime? endDate,
    int? roomId,
    String? status,
  }) async {
    final params = <String, String>{};
    if (startDate != null) {
      params['start_date'] =
          '${startDate.year.toString().padLeft(4, '0')}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
    }
    if (endDate != null) {
      params['end_date'] =
          '${endDate.year.toString().padLeft(4, '0')}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}';
    }
    if (roomId != null) params['room_id'] = '$roomId';
    if (status != null && status.isNotEmpty) params['status'] = status;

    final uri = Uri.parse('$_baseUrl/orders').replace(queryParameters: params.isNotEmpty ? params : null);
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Orders request timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load orders (${res.statusCode})');
    }

    final body = jsonDecode(res.body);
    if (body is! List) return [];
    return body.whereType<Map<String, dynamic>>().map(Order.fromJson).toList();
  }

  Future<void> updateOrderStatus(int id, String status) async {
    final uri = Uri.parse('$_baseUrl/orders/$id/status');
    http.Response res;
    try {
      res = await _client
          .patch(
            uri,
            headers: await _headers(),
            body: jsonEncode({'status': status}),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Update order timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to update order status (${res.statusCode})');
    }
  }

  Future<List<Map<String, dynamic>>> getChats({int? roomId}) async {
    final uri = Uri.parse('$_baseUrl/chats').replace(
        queryParameters: roomId != null ? {'room_id': '$roomId'} : null);
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Chats request timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load chats (${res.statusCode})');
    }
    final body = jsonDecode(res.body);
    if (body is! List) return [];
    return body.whereType<Map<String, dynamic>>().toList();
  }

  /// Get all chats including checked-out ones with check-in status information
  Future<List<Map<String, dynamic>>> getAllChats({int? roomId}) async {
    final uri = Uri.parse('$_baseUrl/chats/all').replace(
        queryParameters: roomId != null ? {'room_id': '$roomId'} : null);
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Chats request timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load chats (${res.statusCode})');
    }
    final body = jsonDecode(res.body);
    if (body is! List) return [];
    return body.whereType<Map<String, dynamic>>().toList();
  }

  Future<Map<String, dynamic>> getChat(int id) async {
    final uri = Uri.parse('$_baseUrl/chats/$id');
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Chat request timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load chat (${res.statusCode})');
    }
    final json = jsonDecode(res.body);
    if (json is Map<String, dynamic>) return json;
    throw Exception('Invalid chat response');
  }

  Future<Map<String, dynamic>> createChat(int roomId) async {
    final uri = Uri.parse('$_baseUrl/chats');
    http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: await _headers(),
            body: jsonEncode({'room_id': roomId}),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Create chat timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Failed to create chat (${res.statusCode})');
    }
    final json = jsonDecode(res.body);
    if (json is Map<String, dynamic>) return json;
    throw Exception('Invalid chat response');
  }

  Future<void> markMessagesAsRead(int chatId) async {
    final uri = Uri.parse('$_baseUrl/chats/$chatId/mark-read');
    http.Response res;
    try {
      res = await _client
          .patch(
            uri,
            headers: await _headers(),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Mark messages as read timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to mark messages as read (${res.statusCode})');
    }
  }

  Future<List<Room>> getRooms({int? hotelId, String? status}) async {
    final queryParams = <String, String>{};
    if (hotelId != null) queryParams['hotel_id'] = '$hotelId';
    if (status != null && status.isNotEmpty) queryParams['status'] = status;

    final uri = Uri.parse('$_baseUrl/rooms')
        .replace(queryParameters: queryParams.isEmpty ? null : queryParams);
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Rooms request timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load rooms (${res.statusCode})');
    }

    final body = jsonDecode(res.body);
    if (body is! List) return [];
    return body.whereType<Map<String, dynamic>>().map(Room.fromJson).toList();
  }

  Future<List<RoomCheckIn>> getRoomCheckIns(
      {int? hotelId, int? roomId, String? status}) async {
    final queryParams = <String, String>{};
    if (hotelId != null) queryParams['hotel_id'] = '$hotelId';
    if (roomId != null) queryParams['room_id'] = '$roomId';
    if (status != null && status.isNotEmpty) queryParams['status'] = status;

    final uri = Uri.parse('$_baseUrl/checkins')
        .replace(queryParameters: queryParams.isEmpty ? null : queryParams);
    http.Response res;
    try {
      res = await _client.get(uri, headers: await _headers()).timeout(_timeout);
    } on TimeoutException {
      throw Exception('Check-ins request timed out. Check server / network.');
    }
    _checkResponse(res);
    if (res.statusCode != 200) {
      throw Exception('Failed to load check-ins (${res.statusCode})');
    }

    final body = jsonDecode(res.body);
    if (body is! List) return [];
    return body
        .whereType<Map<String, dynamic>>()
        .map(RoomCheckIn.fromJson)
        .toList();
  }

  Future<Room> checkInRoom(
    int roomId, {
    required String guestName,
    String? guestPhone,
    String? guestEmail,
    String? notes,
  }) async {
    final uri = Uri.parse('$_baseUrl/rooms/$roomId/checkin');
    final payload = <String, dynamic>{
      'guest_name': guestName,
    };
    if (guestPhone != null && guestPhone.isNotEmpty)
      payload['guest_phone'] = guestPhone;
    if (guestEmail != null && guestEmail.isNotEmpty)
      payload['guest_email'] = guestEmail;
    if (notes != null && notes.isNotEmpty) payload['notes'] = notes;

    http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Check-in request timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200 && res.statusCode != 201) {
      final errorBody = jsonDecode(res.body);
      final errorMsg = errorBody is Map && errorBody.containsKey('error')
          ? errorBody['error'] as String
          : 'Failed to check in room (${res.statusCode})';
      throw Exception(errorMsg);
    }

    final json = jsonDecode(res.body);
    if (json is Map<String, dynamic> && json.containsKey('room')) {
      return Room.fromJson(json['room'] as Map<String, dynamic>);
    }
    throw Exception('Invalid check-in response');
  }

  Future<void> checkoutRoom(int checkInId) async {
    final uri = Uri.parse('$_baseUrl/checkins/$checkInId/checkout');
    http.Response res;
    try {
      res = await _client
          .patch(
            uri,
            headers: await _headers(),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Checkout request timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200) {
      final errorBody = jsonDecode(res.body);
      final errorMsg = errorBody is Map && errorBody.containsKey('error')
          ? errorBody['error'] as String
          : 'Failed to checkout room (${res.statusCode})';
      throw Exception(errorMsg);
    }
  }

  /// Register reception device FCM token for push notifications (authenticated endpoint)
  /// Uses UUID to uniquely identify each device, allowing multiple devices per user
  /// hotel_id is obtained from the JWT token, so it doesn't need to be passed
  Future<void> registerReceptionDevice({
    required String fcmToken,
    required String uuid,
    String? deviceName,
    String? deviceType,
    String? manufacturer,
    String? model,
    String? brand,
  }) async {
    final uri = Uri.parse('$_baseUrl/devices/register-reception');
    final payload = <String, dynamic>{
      'fcm_token': fcmToken,
      'uuid': uuid,
    };
    if (deviceName != null && deviceName.isNotEmpty) {
      payload['name'] = deviceName;
    }
    if (deviceType != null && deviceType.isNotEmpty) {
      payload['device_type'] = deviceType;
    }
    if (manufacturer != null && manufacturer.isNotEmpty) {
      payload['manufacturer'] = manufacturer;
    }
    if (model != null && model.isNotEmpty) {
      payload['model'] = model;
    }
    if (brand != null && brand.isNotEmpty) {
      payload['brand'] = brand;
    }

    http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('Register device timed out. Check server / network.');
    }

    _checkResponse(res);
    if (res.statusCode != 200) {
      try {
        final errorBody = jsonDecode(res.body);
        final errorMsg = errorBody is Map && errorBody.containsKey('error')
            ? errorBody['error'] as String
            : 'Failed to register reception device (${res.statusCode})';
        throw Exception(errorMsg);
      } catch (e) {
        throw Exception('Failed to register reception device (${res.statusCode})');
      }
    }
  }

  Future<Map<String, String>> _headers() async {
    final h = <String, String>{'Content-Type': 'application/json'};
    final session = await _store.read();
    if (session != null && session.token.isNotEmpty) {
      h['Authorization'] = 'Bearer ${session.token}';
    }
    return h;
  }

  void _handleUnauthorized() {
    // Try instance callback first, then global callback
    _onUnauthorized?.call();
    if (_onUnauthorized == null && _globalOnUnauthorized != null) {
      _globalOnUnauthorized?.call();
    }
  }

  void _checkResponse(http.Response res) {
    if (res.statusCode == 401) {
      _handleUnauthorized();
      throw Exception('Unauthorized - Please login again');
    }
  }
}
