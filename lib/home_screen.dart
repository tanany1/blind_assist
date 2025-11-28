import 'dart:async';
import 'package:blind_assist/notification_center_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'notification_services.dart';
import 'language_service.dart'; // IMPORT LOCALIZATION

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FlutterTts flutterTts = FlutterTts();
  String _status = ""; // Initialize empty, set in initState

  String _userName = "";
  String _emergencyContactName = "";
  String _emergencyContactNumber = "";

  final _nameController = TextEditingController();
  final _eNameController = TextEditingController();
  final _eNumController = TextEditingController();

  late NotificationService _notificationService;

  final String _braceletMacId = "345F455620DB";

  late DatabaseReference _braceletRef;
  StreamSubscription<DatabaseEvent>? _rfidListener;
  StreamSubscription<DatabaseEvent>? _buttonStateListener;

  final Map<String, Map<String, dynamic>> _cardDatabase = {
    "4C19E32E": {
      "busRoute": "Route 5 - Downtown",
      "departure": "10:30 AM",
      "namesList": ["Ahmed", "Mohamed", "Ali"]
    },
    "F3CBB810": {
      "busRoute": "Route 9 - Crosstown",
      "departure": "11:00 AM",
      "namesList": ["Fatma", "Shrouk", "Mai"]
    },
  };

  @override
  void initState() {
    super.initState();
    // We delay this slightly so context is available for translation
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setState(() {
        _status = AppLocalizations.get('loading_user', context);
      });
      _initTts();
      _notificationService = Provider.of<NotificationService>(context, listen: false);
      _loadUserData();
    });
  }

  @override
  void dispose() {
    _rfidListener?.cancel();
    _buttonStateListener?.cancel();
    _nameController.dispose();
    _eNameController.dispose();
    _eNumController.dispose();
    super.dispose();
  }

  void _initTts() async {
    // Change TTS language based on App Locale
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    if (langProvider.appLocale.languageCode == 'ar') {
      await flutterTts.setLanguage("ar");
    } else {
      await flutterTts.setLanguage("en-US");
    }
    await flutterTts.setSpeechRate(0.5);
    await flutterTts.setVolume(1.0);
    await flutterTts.setPitch(1.0);
  }

  Future<void> _speak(String text) async {
    setState(() {
      _status = text;
    });
    await flutterTts.speak(text);
  }

  Future<void> _loadUserData() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _userName = prefs.getString('userName') ?? '';
      _emergencyContactName = prefs.getString('emergencyName') ?? '';
      _emergencyContactNumber = prefs.getString('emergencyNumber') ?? '';
    });

    if (_userName.isEmpty || _emergencyContactNumber.isEmpty || _emergencyContactName.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showSetupDialog();
      });
    } else {
      setState(() {
        _status = AppLocalizations.get('ready_scan', context);
      });
      _initFirebaseListener();
    }
  }

  Future<void> _showSetupDialog() async {
    _nameController.text = _userName;
    _eNameController.text = _emergencyContactName;
    _eNumController.text = _emergencyContactNumber;

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(AppLocalizations.get('welcome_title', context)),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                Text(AppLocalizations.get('setup_profile', context)),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(labelText: AppLocalizations.get('name_label', context)),
                ),
                TextField(
                  controller: _eNameController,
                  decoration: InputDecoration(labelText: AppLocalizations.get('emergency_name', context)),
                ),
                TextField(
                  controller: _eNumController,
                  decoration: InputDecoration(labelText: AppLocalizations.get('emergency_num', context)),
                  keyboardType: TextInputType.phone,
                ),
              ],
            ),
          ),
          actions: <Widget>[
            ElevatedButton(
              child: Text(AppLocalizations.get('save_btn', context)),
              onPressed: () {
                _saveUserData();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveUserData() async {
    if (_nameController.text.isEmpty || _eNameController.text.isEmpty || _eNumController.text.isEmpty) {
      _speak(AppLocalizations.get('fill_fields', context));
      return;
    }

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('userName', _nameController.text);
    await prefs.setString('emergencyName', _eNameController.text);
    await prefs.setString('emergencyNumber', _eNumController.text);

    setState(() {
      _userName = _nameController.text;
      _emergencyContactName = _eNameController.text;
      _emergencyContactNumber = _eNumController.text;
    });

    Navigator.of(context).pop();
    _speak(AppLocalizations.get('data_saved', context));

    _notificationService.addNotification(
        AppLocalizations.get('profile_updated', context),
        AppLocalizations.get('user_data_saved', context),
        NotificationType.info);
    _initFirebaseListener();
  }

  void _initFirebaseListener() {
    _braceletRef = FirebaseDatabase.instance.ref("/devices/$_braceletMacId");

    _rfidListener?.cancel();
    _rfidListener = _braceletRef.child("rfid/uid").onValue.listen((DatabaseEvent event) {
      final dynamic uidValue = event.snapshot.value;
      if (uidValue == null) return;
      _processScannedCard(uidValue.toString());
    });

    _buttonStateListener?.cancel();
    _buttonStateListener = _braceletRef.child("button/state").onValue.listen(_handleButtonPress, onError: (error) {
      print("Button press listener error: $error");
    });
  }

  void _handleButtonPress(DatabaseEvent event) async {
    if (!mounted) return;
    final dynamic state = event.snapshot.value;
    if (state == null || state is! bool || state == false) return;

    try {
      final DataSnapshot buttonDataSnapshot = await _braceletRef.child("button").get();

      if (!buttonDataSnapshot.exists || buttonDataSnapshot.value == null) {
        _showInfoDialog(
            AppLocalizations.get('button_alert_title', context),
            AppLocalizations.get('button_pressed_nodata', context)
        );
        return;
      }

      final buttonData = buttonDataSnapshot.value as Map<dynamic, dynamic>;
      final String datetime = buttonData['datetime'] ?? 'No time recorded';
      final double latitude = (buttonData['press_latitude'] ?? 0.0).toDouble();
      final double longitude = (buttonData['press_longitude'] ?? 0.0).toDouble();

      String message;
      String intro = AppLocalizations.get('button_pressed_loc', context);
      String locLbl = AppLocalizations.get('loc_label', context);

      if (latitude == 0.0 || longitude == 0.0) {
        message = "$intro $datetime. $locLbl N/A";
      } else {
        message = "$intro $datetime.\n$locLbl $latitude, $longitude";
      }

      _notificationService.addNotification(
          AppLocalizations.get('button_alert_title', context),
          message, NotificationType.info);
      _showInfoDialog(AppLocalizations.get('button_alert_title', context), message);

    } catch (e) {
      // Fallback
      _showInfoDialog("Alert", "Button pressed");
    }
  }

  Future<void> _showInfoDialog(String title, String message) async {
    _speak(message);
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            ElevatedButton(
              child: Text(AppLocalizations.get('ok_btn', context)),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _processScannedCard(String uid) {
    if (uid.isEmpty || uid == "none scanned") {
      setState(() {
        _status = AppLocalizations.get('ready_scan', context);
      });
      return;
    }

    if (_cardDatabase.containsKey(uid)) {
      final cardData = _cardDatabase[uid]!;
      final List<String> namesList = (cardData['namesList'] as List<dynamic>)
          .map((item) => item.toString())
          .toList();

      if (namesList.any((name) => name.toLowerCase() == _userName.toLowerCase())) {
        _handleCorrectBus(cardData);
      } else {
        _handleWrongBus(cardData);
      }
    } else {
      _speak(AppLocalizations.get('unknown_card', context));
      _sendVibrationPattern("error");
      _notificationService.addNotification(
          AppLocalizations.get('scan_error', context),
          "${AppLocalizations.get('unknown_card', context)} (UID: $uid)",
          NotificationType.warning);
    }
  }

  void _handleCorrectBus(Map<String, dynamic> cardData) {
    String route = cardData['busRoute'];
    String departure = cardData['departure'];

    // Construct message: "This is the correct bus for [Name]. Route: [Route]"
    String msg = "${AppLocalizations.get('correct_bus_speak', context)} $_userName. $route.";

    _speak(msg);
    _sendVibrationPattern("true");
    _notificationService.addNotification(
        "Correct Bus", "$route. $departure.", NotificationType.info);

    _checkDepartureTime(departure, route);
  }

  void _checkDepartureTime(String departureString, String route) {
    try {
      final DateFormat format = DateFormat("h:mm a");
      final DateTime departureTime = format.parse(departureString);
      final DateTime now = DateTime.now();
      DateTime todayDeparture = DateTime(
          now.year, now.month, now.day, departureTime.hour, departureTime.minute);
      final Duration difference = todayDeparture.difference(now);

      if (difference.isNegative) {
        String msg = "${AppLocalizations.get('bus_left', context)} $departureString.";
        _speak(msg);
      } else if (difference.inMinutes <= 15) {
        // Alert: Your bus [route] is departing in [min] minutes
        String alertMessage = "${AppLocalizations.get('dep_alert', context)} $route ${AppLocalizations.get('is_departing', context)} ${difference.inMinutes} ${AppLocalizations.get('minutes', context)}.";
        _speak(alertMessage);
        _notificationService.addNotification("Alert", alertMessage, NotificationType.warning);
      }
    } catch (e) {
      // fail silently
    }
  }

  void _handleWrongBus(Map<String, dynamic> cardData) {
    String route = cardData['busRoute'];
    // This is not your bus [Name]. This bus is for [Route]
    String msg = "${AppLocalizations.get('wrong_bus_speak', context)} $_userName. ${AppLocalizations.get('this_bus_is_for', context)} $route.";

    _speak(msg);
    _sendVibrationPattern("false");
    _notificationService.addNotification(
        AppLocalizations.get('wrong_bus_log', context), msg, NotificationType.warning);
  }

  Future<void> _sendVibrationPattern(String pattern) async {
    // ... (Your existing vibration logic stays the same) ...
    try {
      await _braceletRef.child("buzzer").set(pattern);
      if (pattern == "true" || pattern == "false" || pattern == "error") {
        Timer(const Duration(seconds: 5, milliseconds: 100), () {
          _braceletRef.child("buzzer").set("stop");
        });
      }
    } catch (e) {
      // _speak("Connection error");
    }
  }

  Future<void> _handleEmergency() async {
    if (_emergencyContactNumber.isEmpty) {
      _speak(AppLocalizations.get('emergency_not_set', context));
      _showSetupDialog();
      return;
    }

    _speak(AppLocalizations.get('emergency_activated', context));
    _notificationService.addNotification("Emergency",
        AppLocalizations.get('emergency_activated', context), NotificationType.emergency);

    try {
      final DataSnapshot gpsSnapshot = await _braceletRef.child("gps").get();
      if (!gpsSnapshot.exists || gpsSnapshot.value == null) {
        // _speak("Error...");
        return;
      }

      final gpsData = gpsSnapshot.value as Map<dynamic, dynamic>;
      final double latitude = (gpsData['latitude'] ?? 0.0).toDouble();
      final double longitude = (gpsData['longitude'] ?? 0.0).toDouble();

      if (latitude == 0.0 || longitude == 0.0) {
        _speak(AppLocalizations.get('no_gps', context));
        return;
      }

      String googleMapsUrl = 'https://www.google.com/maps?q=$latitude,$longitude';
      String message = "EMERGENCY from $_userName for $_emergencyContactName. Location: $latitude, $longitude";

      final Uri smsUri = Uri(
        scheme: 'sms',
        path: _emergencyContactNumber,
        queryParameters: <String, String>{'body': message},
      );

      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri);
        _notificationService.addNotification(
            AppLocalizations.get('emergency_sent', context),
            AppLocalizations.get('sms_opened', context),
            NotificationType.emergency);
      } else {
        _speak("Error opening SMS");
      }
    } catch (e) {
      _speak("Error");
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen to LanguageProvider for RTL handling
    var langProvider = Provider.of<LanguageProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.get('app_title', context),
            style: const TextStyle(fontSize: 22, color: Color(0xFFB99B6B))),
        backgroundColor: const Color(0xFF1A1A1A),
        actions: [
          // --- 1. THE LANGUAGE SWITCHER ---
          PopupMenuButton<String>(
            icon: const Icon(Icons.public, color: Color(0xFFB99B6B)), // Earth Icon
            onSelected: (String value) {
              if (value == 'ar') {
                langProvider.changeLanguage(const Locale('ar'));
                _initTts(); // Reset TTS language
              } else {
                langProvider.changeLanguage(const Locale('en'));
                _initTts();
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'en',
                child: Text('English'),
              ),
              const PopupMenuItem<String>(
                value: 'ar',
                child: Text('العربية'),
              ),
            ],
          ),

          // --- 2. NOTIFICATIONS ---
          Consumer<NotificationService>(
            builder: (context, service, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_outlined,
                        color: Color(0xFFB99B6B), size: 28),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const NotificationCenterScreen()),
                      );
                    },
                    tooltip: AppLocalizations.get('notif_center', context),
                  ),
                  if (service.unreadCount > 0)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '${service.unreadCount}',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),

          // --- 3. SETTINGS ---
          IconButton(
            icon: const Icon(Icons.settings, color: Color(0xFFB99B6B)),
            onPressed: _showSetupDialog,
            tooltip: AppLocalizations.get('settings_tooltip', context),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _userName.isEmpty
                    ? AppLocalizations.get('setup_profile', context)
                    : "${AppLocalizations.get('welcome_user', context)} $_userName.\n${AppLocalizations.get('waiting_scan', context)}",
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFA9A9A9), fontSize: 20),
              ),
              const SizedBox(height: 20),
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF404040),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFB99B6B), width: 5),
                  ),
                  child: Center(
                    child: Text(
                      _status,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 24),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),
              Expanded(
                flex: 1,
                child: ElevatedButton(
                  onPressed: _handleEmergency,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade900,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.emergency_share, size: 40),
                      const SizedBox(width: 16),
                      Text(AppLocalizations.get('emergency_btn', context),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}