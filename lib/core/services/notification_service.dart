import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _channel =
      AndroidNotificationChannel(
    'orders_channel',
    'طلبات جديدة',
    description: 'إشعارات الطلبات الجديدة وتحديثات الطلبات',
    importance: Importance.max,
  );

  Future<void> init({
    required int adminId,
    required String saveTokenUrl,
  }) async {
    await _requestPermission();
    await _initLocalNotifications();
    await _setupForeground();
    await _saveToken(adminId, saveTokenUrl);
    _listenTokenRefresh(adminId, saveTokenUrl);
    _handleBackgroundTap();
    await _handleTerminatedTap();
  }

  Future<void> _requestPermission() async {
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
  }

  Future<void> _initLocalNotifications() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');

    const settings = InitializationSettings(android: android);

    await _local.initialize(
      settings,
      onDidReceiveNotificationResponse: (details) {
        if (details.payload == null || details.payload!.isEmpty) return;
        final data = jsonDecode(details.payload!);
        _handleNavigation(Map<String, dynamic>.from(data));
      },
    );

    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
  }

  Future<void> _setupForeground() async {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      final notification = message.notification;
      if (notification == null) return;

      await _local.show(
        notification.hashCode,
        notification.title ?? 'إشعار جديد',
        notification.body ?? '',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    });
  }

  Future<void> _saveToken(int adminId, String saveTokenUrl) async {
    final token = await _messaging.getToken();
    if (token == null || token.isEmpty) return;

    await http.post(
      Uri.parse(saveTokenUrl),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'admin_id': adminId,
        'fcm_token': token,
        'platform': Platform.isAndroid ? 'android' : 'ios',
      }),
    );
  }

  void _listenTokenRefresh(int adminId, String saveTokenUrl) {
    _messaging.onTokenRefresh.listen((newToken) async {
      await http.post(
        Uri.parse(saveTokenUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'admin_id': adminId,
          'fcm_token': newToken,
          'platform': Platform.isAndroid ? 'android' : 'ios',
        }),
      );
    });
  }

  void _handleBackgroundTap() {
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _handleNavigation(message.data);
    });
  }

  Future<void> _handleTerminatedTap() async {
    final message = await _messaging.getInitialMessage();
    if (message != null) {
      _handleNavigation(message.data);
    }
  }

  void _handleNavigation(Map<String, dynamic> data) {
    final type = data['type']?.toString();
    final orderId = data['order_id']?.toString();

    if (type == 'new_order' && orderId != null) {
      Get.toNamed('/order-details', arguments: {'order_id': orderId});
    }
  }
}