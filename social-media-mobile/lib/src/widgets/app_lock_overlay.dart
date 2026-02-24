import 'package:flutter/material.dart';

class AppLockOverlay extends StatelessWidget {
  final bool isAuthenticating;
  final VoidCallback onUnlock;

  const AppLockOverlay({
    super.key,
    required this.isAuthenticating,
    required this.onUnlock,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withAlpha(200),
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 64, color: Colors.white),
              const SizedBox(height: 16),
              const Text(
                'Unlock to continue',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: isAuthenticating ? null : onUnlock,
                child: Text(isAuthenticating ? 'Unlocking...' : 'Unlock'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
