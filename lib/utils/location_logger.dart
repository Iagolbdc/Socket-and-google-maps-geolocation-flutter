import 'package:flutter/material.dart';

class LocationLogger {
  void info(String message) => debugPrint('ℹ️ $message');
  void error(String message) => debugPrint('❌ $message');
  void warning(String message) => debugPrint('⚠️ $message');
  void success(String message) => debugPrint('✅ $message');
}
