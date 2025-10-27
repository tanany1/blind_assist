import 'package:flutter/foundation.dart';
import 'dart:collection'; // For UnmodifiableListView

// 1. Define the types of notifications
enum NotificationType { info, warning, emergency }

// 2. Define the Notification data model
class AppNotification {
  final String id;
  final String title;
  final String message;
  final DateTime timestamp;
  final NotificationType type;
  bool isRead;

  AppNotification({
    required this.title,
    required this.message,
    this.type = NotificationType.info,
  })  : id = UniqueKey().toString(),
        timestamp = DateTime.now(),
        isRead = false;
}

// 3. Define the Service class that manages the list
class NotificationService extends ChangeNotifier {
  // Use a private list
  final List<AppNotification> _notifications = [];

  // Provide a public, unmodifiable view of the notifications
  // This prevents other parts of the app from adding/removing directly
  UnmodifiableListView<AppNotification> get notifications =>
      UnmodifiableListView(_notifications);

  // Getter for the count of unread notifications
  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  // Method to add a new notification
  void addNotification(String title, String message,
      [NotificationType type = NotificationType.info]) {
    final notification =
    AppNotification(title: title, message: message, type: type);

    // Add to the beginning of the list (newest first)
    _notifications.insert(0, notification);

    // Notify all listeners (like the UI) that the data has changed
    notifyListeners();
  }

  // Method to mark a specific notification as read
  void markAsRead(String id) {
    try {
      final notification = _notifications.firstWhere((n) => n.id == id);
      if (!notification.isRead) {
        notification.isRead = true;
        notifyListeners();
      }
    } catch (e) {
      // Notification not found, do nothing
      print("Could not find notification with id $id to mark as read.");
    }
  }

  // Method to mark all as read
  void markAllAsRead() {
    for (var notification in _notifications) {
      notification.isRead = true;
    }
    notifyListeners();
  }
}