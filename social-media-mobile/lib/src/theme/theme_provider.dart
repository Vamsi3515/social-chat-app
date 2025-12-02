import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Simple ThemeMode provider. Defaults to light mode.
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);
