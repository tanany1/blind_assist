import 'package:flutter/material.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const String routeName = "Splash";

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const HomeScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              "assets/app_icon.jpg",
              fit: BoxFit.fill,
              width: 250,
              height: 250,
            ),
            SizedBox(height: 15,),
            Text("الرفيق الذكي للمكفوفين", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold ,color: const Color(0xFFB99B6B))),
            SizedBox(height: 5,),
            Text("في تنقلات الحج والعمرة", style: TextStyle(fontSize: 18,color: const Color(0xFFB99B6B))),
          ],
        ),
      ),
    );
  }
}