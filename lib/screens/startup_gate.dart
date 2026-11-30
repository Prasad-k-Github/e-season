import 'package:flutter/material.dart';

import 'package:e_season/screens/dashboard_screen.dart';
import 'package:e_season/screens/home_screen.dart';
import 'package:e_season/services/session_store.dart';

/// The first screen. If the passenger signed in before and the token was kept
/// on the phone, go straight to the dashboard instead of asking for the
/// password again. The dashboard checks the token with the server: when it has
/// expired (or the account was switched off) the passenger lands on the login
/// screen with the reason, and offline the saved session is kept.
class StartupGate extends StatefulWidget {
  final SessionStore? session;

  /// Replaced in tests.
  final WidgetBuilder? home;
  final WidgetBuilder? dashboard;
  const StartupGate({super.key, this.session, this.home, this.dashboard});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  late final Future<bool> _signedIn = _check();

  Future<bool> _check() async {
    try {
      final token = await (widget.session ?? SecureSessionStore()).readToken();
      return token != null && token.isNotEmpty;
    } catch (_) {
      return false; // storage unavailable: just show the welcome screen
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _signedIn,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(
              backgroundColor: Color(0xFF0A2558),
              body: Center(child: CircularProgressIndicator(color: Color(0xFFE8A020))),
            );
          }
          return snap.data == true
              ? (widget.dashboard ?? (_) => const DashboardScreen())(context)
              : (widget.home ?? (_) => const HomeScreen())(context);
        },
      );
}
