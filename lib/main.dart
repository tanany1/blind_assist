import 'package:blind_assist/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:provider/provider.dart';
import 'package:flutter_localizations/flutter_localizations.dart'; // IMPORT THIS

import 'notification_services.dart';
import 'language_service.dart'; // IMPORT THIS

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Load saved language before app starts
  LanguageProvider languageProvider = LanguageProvider();
  await languageProvider.fetchLocale();

  runApp(
    MultiProvider( // Use MultiProvider to handle both services
      providers: [
        ChangeNotifierProvider(create: (_) => NotificationService()),
        ChangeNotifierProvider(create: (_) => languageProvider),
      ],
      child: const BlindAssistApp(),
    ),
  );
}

class BlindAssistApp extends StatelessWidget {
  const BlindAssistApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Listen to the LanguageProvider to rebuild app when language changes
    return Consumer<LanguageProvider>(
      builder: (context, languageProvider, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Bus Assistant',
          // 1. SET LOCALE FROM PROVIDER
          locale: languageProvider.appLocale,

          // 2. SETUP DELEGATES FOR RTL/LTR SUPPORT
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],

          // 3. SUPPORTED LANGUAGES
          supportedLocales: const [
            Locale('en', 'US'),
            Locale('ar', 'AE'),
          ],

          theme: ThemeData(
            brightness: Brightness.dark,
            primaryColor: Colors.amber,
            // Ensure font family works for Arabic if needed, default usually works
            scaffoldBackgroundColor: const Color(0xFF1A1A1A),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF1A1A1A),
              foregroundColor: Color(0xFFB99B6B),
            ),
            textTheme: const TextTheme(
              bodyLarge: TextStyle(color: Colors.white, fontSize: 24),
              bodyMedium: TextStyle(color: Colors.white, fontSize: 20),
              titleMedium: TextStyle(color: Colors.white),
              labelLarge: TextStyle(color: Colors.white),
            ),
            inputDecorationTheme: const InputDecorationTheme(
              labelStyle: TextStyle(color: Color(0xFFB99B6B)),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFB99B6B)),
              ),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFB99B6B),
                foregroundColor: Colors.black,
                textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ), dialogTheme: DialogThemeData(backgroundColor: const Color(0xFF2C2C2C)),
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}