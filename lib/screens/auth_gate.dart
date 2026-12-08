import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/session_provider.dart';
import 'home_screen.dart';
import 'onboarding_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final session = context.read<SessionProvider>();
    final revision = session.revision;
    bool current() => mounted && session.revision == revision;
    try {
      final profile = await AuthService(context.read<CookieRequest>())
          .restoreSession(isCurrent: current);
      if (profile != null && current()) session.setProfile(profile);
    } catch (_) {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<SessionProvider>().profile;
    // A new account fills in its profile and accepts the privacy policy first
    if (profile != null && !profile.isOnboarded) return const OnboardingScreen();
    return const HomeScreen();
  }
}
