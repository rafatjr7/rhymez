import 'package:alaa_core/alaa_core.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const RhymezApp());
}

class RhymezApp extends StatelessWidget {
  const RhymezApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rhymez',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF2D55),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const ScaffoldPage(),
    );
  }
}

class ScaffoldPage extends StatelessWidget {
  const ScaffoldPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.library_music, size: 72),
              const SizedBox(height: 16),
              Text(
                'Rhymez',
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 8),
              Text(
                'M0 pipeline verified — alaa_core wired in',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 32),
              const _CoreProbe(),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoreProbe extends StatelessWidget {
  const _CoreProbe();

  static const _sample = '[00:12.34]Is this the real thing?\n'
      '[00:15.60]Is this just fantasy?';

  @override
  Widget build(BuildContext context) {
    final doc = parseLrc(_sample);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'alaa_core parsed ${doc.lines.length} lyric lines'
          '${doc.isSynced ? ', synced' : ', unsynced'}',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'active @20s: "${doc.lineAt(const Duration(seconds: 20))?.text ?? ''}"',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}