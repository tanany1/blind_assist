import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageProvider extends ChangeNotifier {
  Locale _appLocale = const Locale('en');

  Locale get appLocale => _appLocale;

  // Load saved language on startup
  fetchLocale() async {
    var prefs = await SharedPreferences.getInstance();
    if (prefs.getString('language_code') == null) {
      _appLocale = const Locale('en');
      return Null;
    }
    _appLocale = Locale(prefs.getString('language_code')!);
    notifyListeners();
  }

  // Change language and save preference
  void changeLanguage(Locale type) async {
    var prefs = await SharedPreferences.getInstance();
    if (_appLocale == type) {
      return;
    }
    if (type == const Locale("ar")) {
      _appLocale = const Locale("ar");
      await prefs.setString('language_code', 'ar');
    } else {
      _appLocale = const Locale("en");
      await prefs.setString('language_code', 'en');
    }
    notifyListeners();
  }
}

// THE DICTIONARY
class AppLocalizations {
  static Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'app_title': 'Bus Assistant',
      'loading_user': 'Loading user data...',
      'ready_scan': 'Ready to Scan Bus Card',
      'welcome_title': 'Welcome!',
      'setup_profile': 'Please set up your profile and emergency contact.',
      'name_label': 'Your Name',
      'emergency_name': 'Emergency Contact Name',
      'emergency_num': 'Emergency Contact Number',
      'save_btn': 'Save',
      'fill_fields': 'Please fill all fields to continue.',
      'data_saved': 'Data saved. Ready to scan.',
      'profile_updated': 'Profile Updated',
      'user_data_saved': 'User data saved successfully.',
      'button_alert_title': 'Bracelet Alert',
      'button_pressed_nodata': 'Button pressed, but no data found.',
      'button_pressed_loc': 'Button pressed at',
      'loc_label': 'Location:',
      'ok_btn': 'OK',
      'unknown_card': 'Unknown card scanned.',
      'scan_error': 'Scan Error',
      'correct_bus_speak': 'This is the correct bus for',
      'wrong_bus_speak': 'This is not your bus',
      'wrong_bus_log': 'Scan: Wrong Bus',
      'this_bus_is_for': 'This bus is for',
      'dep_alert': 'Alert: Your bus',
      'is_departing': 'is departing in',
      'minutes': 'minutes',
      'bus_left': 'Note: This bus\'s scheduled departure was at',
      'emergency_not_set': 'Emergency contact not set. Please set it up first.',
      'emergency_activated': 'Emergency activated. Getting location from bracelet...',
      'emergency_sent': 'Emergency Sent',
      'sms_opened': 'SMS application opened to send alert.',
      'no_gps': 'Bracelet does not have a valid GPS lock.',
      'welcome_user': 'Welcome,',
      'waiting_scan': 'Waiting for bracelet scan...',
      'emergency_btn': 'EMERGENCY',
      'settings_tooltip': 'Settings',
      'notif_center': 'Notification Center',
      'no_notifs': 'No notifications yet.',
      'mark_read': 'Mark as Read',
      'mark_all': 'Mark all as read',
      'change_lang': 'Language',
      'splash_title': 'Smart Blind Companion',
      'splash_subtitle': 'For Hajj & Umrah Journeys',
    },
    'ar': {
      'app_title': 'مساعد الحافلات',
      'loading_user': 'جاري تحميل البيانات...',
      'ready_scan': 'جاهز لمسح البطاقة',
      'welcome_title': 'مرحباً!',
      'setup_profile': 'يرجى إعداد ملفك الشخصي وجهة الاتصال للطوارئ.',
      'name_label': 'اسمك',
      'emergency_name': 'اسم جهة الطوارئ',
      'emergency_num': 'رقم جهة الطوارئ',
      'save_btn': 'حفظ',
      'fill_fields': 'يرجى ملء جميع الحقول للمتابعة.',
      'data_saved': 'تم الحفظ. جاهز للمسح.',
      'profile_updated': 'تم تحديث الملف',
      'user_data_saved': 'تم حفظ بيانات المستخدم بنجاح.',
      'button_alert_title': 'تنبيه السوار',
      'button_pressed_nodata': 'تم ضغط الزر، لكن لا توجد بيانات.',
      'button_pressed_loc': 'تم ضغط الزر في',
      'loc_label': 'الموقع:',
      'ok_btn': 'حسناً',
      'unknown_card': 'بطاقة غير معروفة.',
      'scan_error': 'خطأ في المسح',
      'correct_bus_speak': 'هذه هي الحافلة الصحيحة لـ',
      'wrong_bus_speak': 'هذه ليست حافلتك يا',
      'wrong_bus_log': 'مسح: حافلة خاطئة',
      'this_bus_is_for': 'هذه الحافلة مخصصة لـ',
      'dep_alert': 'تنبيه: حافلتك',
      'is_departing': 'ستغادر خلال',
      'minutes': 'دقيقة',
      'bus_left': 'ملاحظة: موعد مغادرة هذه الحافلة كان في',
      'emergency_not_set': 'لم يتم تعيين جهة الطوارئ.',
      'emergency_activated': 'تم تفعيل الطوارئ. جاري تحديد الموقع...',
      'emergency_sent': 'تم إرسال الطوارئ',
      'sms_opened': 'تم فتح تطبيق الرسائل.',
      'no_gps': 'لا يوجد إشارة GPS في السوار.',
      'welcome_user': 'مرحباً،',
      'waiting_scan': 'بانتظار مسح السوار...',
      'emergency_btn': 'طوارئ',
      'settings_tooltip': 'الإعدادات',
      'notif_center': 'مركز الإشعارات',
      'no_notifs': 'لا توجد إشعارات حتى الآن.',
      'mark_read': 'تحديد كمقروء',
      'mark_all': 'قراءة الكل',
      'change_lang': 'اللغة',
      'splash_title': 'الرفيق الذكي للمكفوفين',
      'splash_subtitle': 'في تنقلات الحج والعمرة',
    },
  };

  static String get(String key, BuildContext context) {
    Locale locale = Localizations.localeOf(context);
    return _localizedValues[locale.languageCode]?[key] ?? key;
  }

  // Helper for when context is tricky (like inside pure functions),
  // though passing context is better.
  static String getByCode(String key, String code) {
    return _localizedValues[code]?[key] ?? key;
  }
}