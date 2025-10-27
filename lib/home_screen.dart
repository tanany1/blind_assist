import 'dart:async';
import 'package:blind_assist/notification_center_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart'; // <-- IMPORT FOR DATE PARSING
import 'package:provider/provider.dart';

import 'notification_services.dart'; // <-- IMPORT PROVIDER

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FlutterTts flutterTts = FlutterTts();
  String _status = "Loading user data...";

  // --- User & Emergency Data (Loaded from SharedPreferences) ---
  String _userName = "";
  String _emergencyContactName = "";
  String _emergencyContactNumber = "";

  // --- Controllers for the setup dialog ---
  final _nameController = TextEditingController();
  final _eNameController = TextEditingController();
  final _eNumController = TextEditingController();

  // --- Notification Service ---
  late NotificationService _notificationService;

  // --- FIREBASE & BRACELET INTEGRATION ---

  // ▼▼▼ IMPORTANT: PASTE YOUR BRACELET'S MAC ADDRESS ID HERE ▼▼▼
  final String _braceletMacId = "345F455620DB"; // Using your existing ID

  late DatabaseReference _braceletRef;
  StreamSubscription<DatabaseEvent>? _rfidListener;
  StreamSubscription<DatabaseEvent>? _buttonStateListener; // <-- Updated name

  // --- MODIFIED: CARD DATABASE ---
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
    // Add your other card UIDs here
  };
  // ---------------------------------

  @override
  void initState() {
    super.initState();
    _initTts();
    // Get the service from context
    _notificationService =
        Provider.of<NotificationService>(context, listen: false);
    // Load user data first
    _loadUserData();
  }

  @override
  void dispose() {
    _rfidListener?.cancel();
    _buttonStateListener?.cancel(); // <-- Updated name
    _nameController.dispose();
    _eNameController.dispose();
    _eNumController.dispose();
    super.dispose();
  }

  // Initialize Text-to-Speech
  void _initTts() {
    flutterTts.setLanguage("en-US");
    flutterTts.setSpeechRate(0.5);
    flutterTts.setVolume(1.0);
    flutterTts.setPitch(1.0);
  }

  // Speak a given text
  Future<void> _speak(String text) async {
    setState(() {
      _status = text;
    });
    await flutterTts.speak(text);
  }

  // --- Load User Data from SharedPreferences ---
  Future<void> _loadUserData() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _userName = prefs.getString('userName') ?? '';
      _emergencyContactName = prefs.getString('emergencyName') ?? '';
      _emergencyContactNumber = prefs.getString('emergencyNumber') ?? '';
    });

    if (_userName.isEmpty ||
        _emergencyContactNumber.isEmpty ||
        _emergencyContactName.isEmpty) {
      // Data is missing, force the user to set it up
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showSetupDialog();
      });
    } else {
      // Data is loaded, proceed with app setup
      _status = "Ready to Scan Bus Card";
      _initFirebaseListener(); // Initialize Firebase *after* data is confirmed
    }
  }

  // --- Show Setup Dialog ---
  Future<void> _showSetupDialog() async {
    // Pre-fill fields if some data already exists
    _nameController.text = _userName;
    _eNameController.text = _emergencyContactName;
    _eNumController.text = _emergencyContactNumber;

    return showDialog<void>(
      context: context,
      barrierDismissible: false, // User must fill this out
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Welcome!'),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                const Text(
                    'Please set up your profile and emergency contact.'),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Your Name'),
                ),
                TextField(
                  controller: _eNameController,
                  decoration: const InputDecoration(
                      labelText: 'Emergency Contact Name'),
                ),
                TextField(
                  controller: _eNumController,
                  decoration: const InputDecoration(
                      labelText: 'Emergency Contact Number'),
                  keyboardType: TextInputType.phone,
                ),
              ],
            ),
          ),
          actions: <Widget>[
            ElevatedButton(
              child: const Text('Save'),
              onPressed: () {
                _saveUserData();
              },
            ),
          ],
        );
      },
    );
  }

  // --- Save User Data to SharedPreferences ---
  Future<void> _saveUserData() async {
    if (_nameController.text.isEmpty ||
        _eNameController.text.isEmpty ||
        _eNumController.text.isEmpty) {
      _speak("Please fill all fields to continue.");
      // Don't pop the dialog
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

    Navigator.of(context).pop(); // Close the dialog
    _speak("Data saved. Ready to scan.");
    // ADD LOG
    _notificationService.addNotification(
        "Profile Updated", "User data saved successfully.", NotificationType.info);
    _initFirebaseListener(); // Start Firebase listener now that setup is done
  }

  /// --- MODIFIED: Initialize Firebase Listener ---
  void _initFirebaseListener() {
    _braceletRef = FirebaseDatabase.instance.ref("/devices/$_braceletMacId");

    // 1. RFID UID Listener
    _rfidListener?.cancel(); // Cancel any existing listener
    _rfidListener =
        _braceletRef.child("rfid/uid").onValue.listen((DatabaseEvent event) {
          final dynamic uidValue = event.snapshot.value;
          if (uidValue == null) return;
          _processScannedCard(uidValue.toString());
        });

    // 2. MODIFIED: Bracelet Button Press Listener
    //    Based on your done.ino file, we listen to the "state" child
    _buttonStateListener?.cancel(); // Cancel any existing listener
    _buttonStateListener = _braceletRef.child("button/state").onValue.listen(_handleButtonPress, onError: (error) {
      print("Button press listener error: $error");
    });

    print(
        "Firebase listeners initialized for $_braceletMacId (RFID and Button)");
  }

  // --- MODIFIED: Handle Bracelet Button Press ---
  // This function is triggered when /devices/MAC_ID/button/state changes
  void _handleButtonPress(DatabaseEvent event) async {
    if (!mounted) return;

    final dynamic state = event.snapshot.value;
    if (state == null || state is! bool || state == false) {
      // We only care about the press event (true)
      // The .ino file handles setting it back to false
      return;
    }

    // state is TRUE, meaning the button was just pressed.
    _speak("Button press detected. Fetching details.");

    try {
      // Get the full data from the "/button" node
      final DataSnapshot buttonDataSnapshot = await _braceletRef.child("button").get();

      if (!buttonDataSnapshot.exists || buttonDataSnapshot.value == null) {
        _showInfoDialog("Bracelet Alert", "Button pressed, but no data found.");
        _notificationService.addNotification(
            "Bracelet Alert", "Button pressed (no extra data).", NotificationType.info);
        return;
      }

      // Parse the data from the .ino file
      final buttonData = buttonDataSnapshot.value as Map<dynamic, dynamic>;
      final String datetime = buttonData['datetime'] ?? 'No time recorded';
      final double latitude = (buttonData['press_latitude'] ?? 0.0).toDouble();
      final double longitude = (buttonData['press_longitude'] ?? 0.0).toDouble();

      String message;
      if (latitude == 0.0 || longitude == 0.0) {
        message = "Button pressed at $datetime. GPS location not available.";
      } else {
        message = "Button pressed at $datetime.\nLocation: $latitude, $longitude";
      }

      // Log the event to the notification center
      _notificationService.addNotification(
          "Bracelet Button Press", message, NotificationType.info);

      // Show the dialog as requested
      _showInfoDialog("Bracelet Alert", message);

    } catch (e) {
      print("Error fetching button press details: $e");
      // Fallback if fetching full data fails
      _showInfoDialog("Bracelet Alert", "Button pressed. Details could not be fetched.");
      _notificationService.addNotification(
          "Bracelet Alert", "Button pressed (details fetch failed).", NotificationType.info);
    }
  }

  // --- NEW: Show Info Dialog ---
  Future<void> _showInfoDialog(String title, String message) async {
    // Speak the message
    _speak(message);

    // Show a dialog
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            ElevatedButton(
              child: const Text('OK'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }


  // --- MODIFIED: Process the scanned card data from Firebase ---
  void _processScannedCard(String uid) {
    if (uid.isEmpty || uid == "none scanned") {
      setState(() {
        _status = "Ready to Scan Bus Card";
      });
      return;
    }

    // 1. Check if card exists in our database
    if (_cardDatabase.containsKey(uid)) {
      final cardData = _cardDatabase[uid]!;

      // 2. Get the list of names.
      final List<String> namesList = (cardData['namesList'] as List<dynamic>)
          .map((item) => item.toString())
          .toList();

      // 3. Check if the user's name is in the list
      if (namesList
          .any((name) => name.toLowerCase() == _userName.toLowerCase())) {
        // User is on the list
        _handleCorrectBus(cardData);
      } else {
        // User is NOT on the list
        _handleWrongBus(cardData);
      }
    } else {
      // Card UID not found in database
      _speak("Unknown card scanned.");
      _sendVibrationPattern("error");
      // ADD LOG
      _notificationService.addNotification(
          "Scan Error", "Unknown card scanned (UID: $uid)", NotificationType.warning);
    }
  }

  // --- MODIFIED: Logic for when the correct bus is detected ---
  void _handleCorrectBus(Map<String, dynamic> cardData) {
    String route = cardData['busRoute'];
    String departure = cardData['departure'];

    _speak("This is the correct bus for $_userName. Route: $route.");
    _sendVibrationPattern("true"); // Sends "true" to ESP
    // ADD LOG
    _notificationService.addNotification(
        "Scan: Correct Bus", "Route: $route. Departure: $departure.", NotificationType.info);

    // NEW: Check departure time
    _checkDepartureTime(departure, route);
  }

  // --- NEW: Check Departure Time ---
  void _checkDepartureTime(String departureString, String route) {
    try {
      // 1. Parse the time string (e.g., "10:30 AM")
      final DateFormat format = DateFormat("h:mm a"); // e.g., "10:30 AM"
      final DateTime departureTime = format.parse(departureString);

      // 2. Get the current time
      final DateTime now = DateTime.now();

      // 3. Create a DateTime object for today's departure
      DateTime todayDeparture = DateTime(
          now.year, now.month, now.day, departureTime.hour, departureTime.minute);

      // 4. Calculate the difference
      final Duration difference = todayDeparture.difference(now);

      if (difference.isNegative) {
        // Bus already left
        _speak("Note: This bus's scheduled departure was at $departureString.");
      } else if (difference.inMinutes <= 15) {
        // Bus is departing soon!
        String alertMessage =
            "Alert: Your bus, $route, is departing in ${difference.inMinutes} minutes.";
        _speak(alertMessage);
        // ADD LOG
        _notificationService.addNotification(
            "Departure Alert", alertMessage, NotificationType.warning);
      }
      // else: Bus is far off, no need to alert
    } catch (e) {
      print("Error parsing departure time: $e");
      // Fail silently, don't crash the app
    }
  }

  // --- MODIFIED: Logic for when the wrong bus is detected ---
  void _handleWrongBus(Map<String, dynamic> cardData) {
    String route = cardData['busRoute'];
    _speak("This is not your bus, $_userName. This bus is for $route.");
    _sendVibrationPattern("false"); // Sends "false" to ESP
    // ADD LOG
    _notificationService.addNotification(
        "Scan: Wrong Bus", "This bus is for $route.", NotificationType.warning);
  }

  /// --- HARDWARE INTEGRATION (FIREBASE) ---
  Future<void> _sendVibrationPattern(String pattern) async {
    print("--- Sending command to bracelet via Firebase ---");
    String command;
    switch (pattern) {
      case "true":
        command = "true";
        break;
      case "false":
        command = "false";
        break;
      case "error":
        command = "error";
        break;
      default:
        command = "stop";
    }

    try {
      // Write the command to the buzzer path
      await _braceletRef.child("buzzer").set(command);
      print("Command '$command' sent successfully.");

      // Send 'stop' after 5 seconds
      if (command == "true" || command == "false" || command == "error") {
        Timer(const Duration(seconds: 5, milliseconds: 100), () {
          _sendVibrationPattern("stop");
          print("Sent 'stop' command after 5 seconds.");
        });
      }
    } catch (e) {
      print("Error sending command to Firebase: $e");
      _speak("Could not connect to bracelet.");
    }
  }

  // --- MODIFIED: Handle the emergency button press ---
  Future<void> _handleEmergency() async {
    // Check if emergency contact is set
    if (_emergencyContactNumber.isEmpty) {
      _speak("Emergency contact not set. Please set it up first.");
      _showSetupDialog();
      return;
    }

    _speak("Emergency activated. Getting location from bracelet...");
    // ADD LOG
    _notificationService.addNotification("Emergency Activated",
        "Attempting to get location from bracelet.", NotificationType.emergency);

    try {
      // 1. Get location data *from Firebase*
      final DataSnapshot gpsSnapshot = await _braceletRef.child("gps").get();

      if (!gpsSnapshot.exists || gpsSnapshot.value == null) {
        _speak("Could not get location from bracelet. Is it connected?");
        _notificationService.addNotification("Emergency Error",
            "Could not get location from bracelet.", NotificationType.emergency);
        return;
      }

      // 2. Parse the location data
      final gpsData = gpsSnapshot.value as Map<dynamic, dynamic>;
      final double latitude = (gpsData['latitude'] ?? 0.0).toDouble();
      final double longitude = (gpsData['longitude'] ?? 0.0).toDouble();

      // 3. Check if the GPS data is valid
      if (latitude == 0.0 || longitude == 0.0) {
        _speak(
            "Bracelet does not have a valid GPS lock. Please move to an open area.");
        _notificationService.addNotification("Emergency Error",
            "Bracelet does not have a valid GPS lock.", NotificationType.emergency);
        return;
      }

      // 4. Create the Google Maps URL and SMS message
      String googleMapsUrl = 'https://www.google.com/maps?q=$latitude,$longitude';
      String message =
          "EMERGENCY from $_userName: I need help! This is an alert for $_emergencyContactName. My current location (from my bracelet) is: $googleMapsUrl";

      // 5. Prepare the SMS URI
      final Uri smsUri = Uri(
        scheme: 'sms',
        path: _emergencyContactNumber, // Use number from SharedPreferences
        queryParameters: <String, String>{
          'body': message,
        },
      );

      // 6. Launch the SMS app
      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri);
        // ADD LOG
        _notificationService.addNotification("Emergency Sent",
            "SMS application opened to send alert.", NotificationType.emergency);
      } else {
        _speak("Could not open SMS application.");
        _notificationService.addNotification("Emergency Error",
            "Could not open SMS application.", NotificationType.emergency);
      }
    } catch (e) {
      print("Error during emergency: $e");
      _speak("Could not get location. Please check your internet connection.");
      // ADD LOG
      _notificationService.addNotification(
          "Emergency Error",
          "Could not get location. Check internet connection.",
          NotificationType.emergency);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bus Assistant',
            style: TextStyle(fontSize: 22, color: Color(0xFFB99B6B))),
        backgroundColor: const Color(0xFF1A1A1A),
        actions: [
          // --- NEW: NOTIFICATION BELL ICON ---
          // Use a Consumer to listen for changes in unreadCount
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
                        MaterialPageRoute(
                          builder: (context) =>
                          const NotificationCenterScreen(),
                        ),
                      );
                    },
                    tooltip: 'Notifications',
                  ),
                  // Show badge if there are unread notifications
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
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          '${service.unreadCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          // --- END OF NOTIFICATION ICON ---

          // Settings button
          IconButton(
            icon: const Icon(Icons.settings, color: Color(0xFFB99B6B)),
            onPressed: _showSetupDialog,
            tooltip: 'Settings',
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Instructions
              Text(
                _userName.isEmpty
                    ? "Please set up your profile..."
                    : "Welcome, $_userName.\nWaiting for bracelet scan...",
                textAlign: TextAlign.center,
                style:
                const TextStyle(color: Color(0xFFA9A9A9), fontSize: 20),
              ),
              const SizedBox(height: 20),

              // Status Display
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF404040),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: const Color(0xFFB99B6B), width: 5),
                  ),
                  child: Center(
                    child: Text(
                      _status,
                      textAlign: TextAlign.center,
                      // Style will be inherited from main.dart's ThemeData
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(fontSize: 24),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),

              // Emergency Button
              Expanded(
                flex: 1,
                child: ElevatedButton(
                  onPressed: _handleEmergency,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade900,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.emergency_share, size: 40),
                      SizedBox(width: 16),
                      Text("EMERGENCY",
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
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