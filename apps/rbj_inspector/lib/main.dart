import 'package:flutter/material.dart';

import 'data/vertical_slice_repository.dart';
import 'ui/inspector/inspector_screen.dart';
import 'ui/inspector/inspector_view_model.dart';

void main() {
  runApp(const RedBlueJamInspectorApp());
}

/// Phase 4 Desktop & Web Playtester and Live Designer Inspector for Red Blue Jam.
class RedBlueJamInspectorApp extends StatefulWidget {
  const RedBlueJamInspectorApp({super.key, this.repository});

  final VerticalSliceRepository? repository;

  @override
  State<RedBlueJamInspectorApp> createState() => _RedBlueJamInspectorAppState();
}

class _RedBlueJamInspectorAppState extends State<RedBlueJamInspectorApp> {
  late final InspectorViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = InspectorViewModel(
      repository: widget.repository ?? const VerticalSliceRepository(),
    )..initialize();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF38A1FF),
      brightness: Brightness.dark,
      surface: const Color(0xFF0F131C),
    );

    return MaterialApp(
      title: 'Red Blue Jam — Inspector',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF0B0E14),
        dividerColor: const Color(0xFF232C3F),
      ),
      home: InspectorScreen(viewModel: _viewModel),
    );
  }
}
