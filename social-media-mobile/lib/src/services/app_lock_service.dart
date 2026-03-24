import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';

class AppLockService extends ChangeNotifier {
  AppLockService._internal();
  static final AppLockService _instance = AppLockService._internal();
  factory AppLockService() => _instance;

  final LocalAuthentication _auth = LocalAuthentication();

  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _needsAuth = false;

  bool get isLocked => _isLocked;
  bool get isAuthenticating => _isAuthenticating;

  Future<void> onAppLifecycle(AppLifecycleState state) async {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        _needsAuth = true;
        _isLocked = true;
        notifyListeners();
        break;
      case AppLifecycleState.resumed:
        if (_needsAuth) {
          _isLocked = true;
          notifyListeners();
          await authenticate();
        }
        break;
      case AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> authenticate() async {
    if (_isAuthenticating) return;
    _isAuthenticating = true;
    notifyListeners();

    try {
      final isSupported = await _auth.isDeviceSupported();
      if (!isSupported) {
        _unlock();
        return;
      }

      final didAuthenticate = await _auth.authenticate(
        localizedReason: 'Unlock to continue',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );

      if (didAuthenticate) {
        _unlock();
      }
    } catch (e) {
      // Keep locked on error; user can retry.
    } finally {
      _isAuthenticating = false;
      notifyListeners();
    }
  }

  void lockNow() {
    _needsAuth = true;
    _isLocked = true;
    notifyListeners();
  }

  void _unlock() {
    _needsAuth = false;
    _isLocked = false;
  }
}
