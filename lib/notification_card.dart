import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'notification_services.dart'; // For formatting the date

class NotificationCard extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onMarkAsRead;

  const NotificationCard({
    super.key,
    required this.notification,
    required this.onMarkAsRead,
  });

  IconData _getIconForType(NotificationType type) {
    switch (type) {
      case NotificationType.emergency:
        return Icons.emergency_share;
      case NotificationType.warning:
        return Icons.warning_amber_rounded;
      case NotificationType.info:
      default:
        return Icons.info_outline;
    }
  }

  Color _getColorForType(NotificationType type) {
    switch (type) {
      case NotificationType.emergency:
        return Colors.red.shade400;
      case NotificationType.warning:
        return Colors.amber.shade600;
      case NotificationType.info:
      default:
        return const Color(0xFFB99B6B); // Your theme's gold color
    }
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = _getColorForType(notification.type);
    final isUnread = !notification.isRead;
    final timeFormat = DateFormat('MMM d, h:mm a'); // e.g., "Oct 26, 10:30 PM"

    return Card(
      color: isUnread ? const Color(0xFF2C2C2C) : const Color(0xFF222222),
      margin: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 8.0),
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: isUnread ? const Color(0xFF555555) : Colors.transparent,
          width: 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_getIconForType(notification.type), color: iconColor, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    notification.title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight:
                      isUnread ? FontWeight.bold : FontWeight.normal,
                      color: isUnread ? Colors.white : Colors.grey[400],
                    ),
                  ),
                ),
                Text(
                  timeFormat.format(notification.timestamp),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[500],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(left: 40.0), // Align with title
              child: Text(
                notification.message,
                style: TextStyle(
                  fontSize: 15,
                  color: isUnread ? Colors.grey[300] : Colors.grey[500],
                ),
              ),
            ),
            if (isUnread) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: onMarkAsRead,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB99B6B),
                    ),
                    child: const Text('Mark as Read'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}