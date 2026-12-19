// Fractals: five chapters, one quiet app.
//
//   chaos game · snowflake · mandelbrot · newton · golden
//
// Run with:  flutter run --profile        (or: -d web-server --web-port 8080)

import 'package:flutter/material.dart';

import 'common.dart';
import 'hub.dart';

void main() => runApp(const FractalApp());

class FractalApp extends StatelessWidget {
  const FractalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'fractals',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Tone.bg,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      ),
      home: const Hub(),
    );
  }
}
