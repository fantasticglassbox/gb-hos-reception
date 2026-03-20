import 'package:flutter/material.dart';

import '../services/auth_controller.dart';
import '../services/reception_api.dart';
import 'home_shell.dart';
import 'login_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _auth = AuthController();
  bool _wasLoggedIn = false;

  @override
  void initState() {
    super.initState();
    // Set global unauthorized callback so any ReceptionApi instance can trigger logout
    ReceptionApi.setGlobalUnauthorizedCallback(() => _auth.logout());
    _auth.load();
  }

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _auth,
      builder: (context, _) {
        final loggedIn = _auth.isLoggedIn;
        if (!_wasLoggedIn && loggedIn) {
          final name = _auth.session?.name?.trim();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  (name != null && name.isNotEmpty)
                      ? 'Welcome, $name'
                      : 'Login successful',
                ),
              ),
            );
          });
        }
        _wasLoggedIn = loggedIn;

        if (_auth.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!_auth.isLoggedIn) {
          return LoginScreen(auth: _auth);
        }

        // Basic role guard - allow hotel_reception and service_reception
        final role = _auth.session?.role ?? '';
        if (role != 'hotel_reception' && role != 'service_reception') {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline,
                        size: 34, color: Color(0xFF6B7280)),
                    const SizedBox(height: 10),
                    Text(
                      'This account is not authorized for reception app (role: ${_auth.session?.role ?? 'unknown'}).',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF6B7280),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _auth.logout,
                      child: const Text('Logout'),
                    )
                  ],
                ),
              ),
            ),
          );
        }

        return HomeShell(auth: _auth);
      },
    );
  }
}
