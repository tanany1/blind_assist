import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  // --- FIREBASE & BRACELET INTEGRATION ---

  // ▼▼▼ IMPORTANT: PASTE YOUR BRACELET'S MAC ADDRESS ID HERE ▼▼▼
  // Get this from your Arduino Serial Monitor
  final String _braceletMacId = "345F455620DB";

  late DatabaseReference _braceletRef;
  StreamSubscription<DatabaseEvent>? _rfidListener;

  // --- MODIFIED: CARD DATABASE ---
  // Now uses "namesList" which is an array of strings.
  // The UIDs MUST be uppercase, just like in your .ino file
  final Map<String, Map<String, dynamic>> _cardDatabase = {
    "4C19E32E": { // Card 1 UID
      "busRoute": "Route 5 - Downtown",
      "departure": "10:30 AM",
      "namesList": ["Ahmed", "Mohamed", "Ali"] // List of passengers
    },
    "F3CBB810": { // Card 2 UID
      "busRoute": "Route 9 - Crosstown",
      "departure": "11:00 AM",
      "namesList": ["Fatma", "Shrouk", "Mai"] // List of passengers
    },
    // Add your other card UIDs here
  };
  // ---------------------------------

  @override
  void initState() {
    super.initState();
    _initTts();
    // Load user data first. This function will also show the setup dialog if needed.
    _loadUserData();
  }

  @override
  void dispose() {
    _rfidListener?.cancel();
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

    if (_userName.isEmpty || _emergencyContactNumber.isEmpty || _emergencyContactName.isEmpty) {
      // Data is missing, force the user to set it up
      // Use addPostFrameCallback to show dialog after build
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
                const Text('Please set up your profile and emergency contact.'),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Your Name'),
                ),
                TextField(
                  controller: _eNameController,
                  decoration: const InputDecoration(labelText: 'Emergency Contact Name'),
                ),
                TextField(
                  controller: _eNumController,
                  decoration: const InputDecoration(labelText: 'Emergency Contact Number'),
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
    if (_nameController.text.isEmpty || _eNameController.text.isEmpty || _eNumController.text.isEmpty) {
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
    _initFirebaseListener(); // Start Firebase listener now that setup is done
  }


  /// --- Initialize Firebase Listener ---
  void _initFirebaseListener() {
    // The "if" check was removed because "345F455620DB" is your correct ID.

    _braceletRef = FirebaseDatabase.instance.ref("/devices/$_braceletMacId");
    _rfidListener = _braceletRef.child("rfid/uid").onValue.listen((DatabaseEvent event) {
      final dynamic uidValue = event.snapshot.value;
      if (uidValue == null) return;
      _processScannedCard(uidValue.toString());
    });
    print("Firebase listener initialized for $_braceletMacId");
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

      // 2. Get the list of names. Ensure it's treated as a List.
      // We cast `as List<dynamic>` and then use .map to convert to List<String>
      final List<String> namesList = (cardData['namesList'] as List<dynamic>)
          .map((item) => item.toString())
          .toList();

      // 3. Check if the user's name is in the list
      // We compare in lowercase to avoid case-sensitivity issues
      if (namesList.any((name) => name.toLowerCase() == _userName.toLowerCase())) {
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
    }
  }


  // --- MODIFIED: Logic for when the correct bus is detected ---
  void _handleCorrectBus(Map<String, dynamic> cardData) {
    String route = cardData['busRoute'];
    _speak("This is the correct bus for $_userName. Route: $route.");
    _sendVibrationPattern("true"); // Sends "true" to ESP
  }

  // --- MODIFIED: Logic for when the wrong bus is detected ---
  void _handleWrongBus(Map<String, dynamic> cardData) {
    String route = cardData['busRoute'];
    _speak("This is not your bus, $_userName. This bus is for $route.");
    _sendVibrationPattern("false"); // Sends "false" to ESP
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

      // If the command was 'true' or 'false', send 'stop' after 5 seconds
      // This is because the .ino file *only* starts the tone. It doesn't stop it.
      // The user's original done.ino doesn't use the duration parameter of tone()
      // in playTrueSound/playFalseSound.
      // UPDATE: The new `done_updated.ino` *does* use the 5000ms duration.
      // This "stop" command is good practice anyway, to make sure it stops.
      if (command == "true" || command == "false") {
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

    try {
      // 1. Get location data *from Firebase*
      // Your .ino file uploads to /gps
      final DataSnapshot gpsSnapshot = await _braceletRef.child("gps").get();

      if (!gpsSnapshot.exists || gpsSnapshot.value == null) {
        _speak("Could not get location from bracelet. Is it connected?");
        return;
      }

      // 2. Parse the location data
      final gpsData = gpsSnapshot.value as Map<dynamic, dynamic>;
      final double latitude = (gpsData['latitude'] ?? 0.0).toDouble();
      final double longitude = (gpsData['longitude'] ?? 0.0).toDouble();

      // 3. Check if the GPS data is valid (your .ino sends 0.0 for invalid)
      if (latitude == 0.0 || longitude == 0.0) {
        _speak("Bracelet does not have a valid GPS lock. Please move to an open area.");
        return;
      }

      // 4. Create the Google Maps URL and SMS message
      String googleMapsUrl = 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
      String message = "EMERGENCY from $_userName: I need help! This is an alert for $_emergencyContactName. My current location (from my bracelet) is: $googleMapsUrl";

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
      } else {
        _speak("Could not open SMS application.");
      }
    } catch (e) {
      print("Error during emergency: $e");
      _speak("Could not get location. Please check your internet connection.");
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bus Assistant' , style: TextStyle(fontSize: 22,color: Color(0xFFB99B6B))),
        backgroundColor: const Color(0xFF1A1A1A),
        actions: [
          // Add a settings button to allow users to change their info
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
                style: const TextStyle(
                    color: Color(0xFFA9A9A9),
                    fontSize: 20
                ),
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
                        color: const Color(0xFFB99B6B),
                        width: 5
                    ),
                  ),
                  child: Center(
                    child: Text(
                      _status,
                      textAlign: TextAlign.center,
                      // Style will be inherited from main.dart's ThemeData
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 24),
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
                          borderRadius: BorderRadius.circular(16)
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 16)
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.emergency_share, size: 40), // Slightly smaller icon
                      SizedBox(width: 16),
                      Text("EMERGENCY", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)), // Slightly smaller text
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
