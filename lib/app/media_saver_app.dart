// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../features/home/presentation/home_page.dart';

class MediaSaverApp extends StatelessWidget {
  const MediaSaverApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Media Saver',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF34423A),
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: const Color(0xFFF0ECE2),
          textTheme: ThemeData.light().textTheme.apply(
            bodyColor: const Color(0xFF28312B),
            displayColor: const Color(0xFF28312B),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFFFBF9F3),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFCEC5B3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFCEC5B3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF536456), width: 1.5),
            ),
          ),
        ),
        home: const HomePage(),
      );
}
