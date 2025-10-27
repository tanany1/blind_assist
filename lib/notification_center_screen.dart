import 'package:blind_assist/notification_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'notification_services.dart';

class NotificationCenterScreen extends StatelessWidget {
  const NotificationCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Use Consumer to listen to changes in NotificationService
    return Consumer<NotificationService>(
      builder: (context, notificationService, child) {
        final notifications = notificationService.notifications;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Notification Center'),
            backgroundColor: const Color(0xFF1A1A1A),
            actions: [
              // Add a button to mark all as read
              if (notificationService.unreadCount > 0)
                IconButton(
                  icon: const Icon(Icons.drafts_outlined, color: Color(0xFFB99B6B)),
                  onPressed: () {
                    notificationService.markAllAsRead();
                  },
                  tooltip: 'Mark all as read',
                ),
            ],
          ),
          body: notifications.isEmpty
              ? const Center(
            child: Text(
              'No notifications yet.',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
          )
              : ListView.builder(
            padding: const EdgeInsets.all(8.0),
            itemCount: notifications.length,
            itemBuilder: (context, index) {
              final notification = notifications[index];
              return NotificationCard(
                notification: notification,
                onMarkAsRead: () {
                  notificationService.markAsRead(notification.id);
                },
              );
            },
          ),
        );
      },
    );
  }
}