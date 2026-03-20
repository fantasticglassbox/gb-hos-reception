import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Handles FCM notifications for the reception app
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // Stream controller for new order events
  final _newOrderController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onNewOrder => _newOrderController.stream;

  // Stream controller for order status update events
  final _orderStatusUpdateController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onOrderStatusUpdate =>
      _orderStatusUpdateController.stream;

  /// Initialize FCM and local notifications
  Future<void> initialize() async {
    // Request permission
    await _requestPermission();

    // Initialize local notifications for foreground
    await _initLocalNotifications();

    // Get FCM token
    final token = await _messaging.getToken();
    debugPrint('Reception FCM Token: ${token?.substring(0, 20)}...');

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle background/terminated messages that opened the app
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessage);

    // Check for initial message (app opened from terminated state)
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleMessage(initialMessage);
    }

    // Listen for token refresh
    _messaging.onTokenRefresh.listen((token) {
      debugPrint('FCM token refreshed: ${token.substring(0, 20)}...');
      // Token will be sent to server on next API call
    });
  }

  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      announcement: true,
      badge: true,
      carPlay: false,
      criticalAlert: true,
      provisional: false,
      sound: true,
    );
    debugPrint('FCM permission status: ${settings.authorizationStatus}');
  }

  Future<void> _initLocalNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        debugPrint('Notification tapped: ${response.payload}');
      },
    );

    // Create notification channel for Android with sound
    // Using a versioned channel ID to ensure settings are applied
    const androidChannel = AndroidNotificationChannel(
      'orders_channel_v2',
      'New Orders',
      description: 'Notifications for new orders',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      enableLights: true,
      sound: RawResourceAndroidNotificationSound('notification_sound'),
    );

    final androidPlugin =
        _localNotifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(androidChannel);
    }
  }

  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('Foreground FCM message: ${message.data}');

    // Show local notification
    _showLocalNotification(message);

    // Handle the message data
    _handleMessage(message);
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    const androidDetails = AndroidNotificationDetails(
      'orders_channel_v2',
      'New Orders',
      channelDescription: 'Notifications for new orders',
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      enableLights: true,
      sound: RawResourceAndroidNotificationSound('notification_sound'),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'notification_sound.mp3',
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      message.hashCode,
      notification.title ?? 'New Order',
      notification.body ?? 'You have a new order',
      details,
    );
  }

  void _handleMessage(RemoteMessage message) {
    debugPrint('Handling FCM message: ${message.data}');

    final data = message.data;
    final type = data['type'];

    switch (type) {
      case 'new_order':
        _newOrderController.add(data);
        break;
      case 'order_confirmed':
      case 'order_in_progress':
      case 'order_completed':
      case 'order_cancelled':
      case 'order_status_update':
        _orderStatusUpdateController.add(data);
        break;
      default:
        debugPrint('Unknown message type: $type');
    }
  }

  /// Get current FCM token
  Future<String?> getToken() async {
    return await _messaging.getToken();
  }

  void dispose() {
    _newOrderController.close();
    _orderStatusUpdateController.close();
  }
}
