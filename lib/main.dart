
import 'package:flutter/material.dart';

void main() {
  runApp(const BtcSignalApp());
}

class BtcSignalApp extends StatelessWidget {
  const BtcSignalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BTC Sinyal V3',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF080B12),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF0B90B),
          secondary: Color(0xFF00C087),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111722),
        title: const Text(
          'BTC SİNYAL V3',
          style: TextStyle(
            color: Color(0xFFF0B90B),
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.candlestick_chart,
              color: Color(0xFFF0B90B),
              size: 70,
            ),
            SizedBox(height: 20),
            Text(
              'BTC SİNYAL V3',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Premium analiz paneli hazırlanıyor',
              style: TextStyle(color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }
}
