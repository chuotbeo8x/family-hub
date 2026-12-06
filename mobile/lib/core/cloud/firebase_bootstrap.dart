import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../platform/platform_runtime.dart';

/// Starts Firebase when the build carries its config. Never throws: without
/// `google-services.json` (or under flutter test) the app simply stays local.
class FirebaseBootstrap {
  FirebaseBootstrap._();

  static bool _ready = false;

  static bool get isReady => _ready;

  static Future<bool> init() async {
    if (_ready) return true;
    if (isFlutterTestEnvironment) {
      return false;
    }
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (e) {
      debugPrint('Firebase not available: $e');
      _ready = false;
    }
    return _ready;
  }
}
