import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/login_screen.dart';
import '../services/session_provider.dart';
import 'left_drawer.dart';
import 'pinjemin_app_bar.dart';

/// Opens the login screen, which closes itself after a successful login.
Future<void> openLogin(BuildContext context) => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );

/// Shows [child] to logged-in users and a login prompt to guests.
///
/// It follows [SessionProvider]: logging in reveals the page, and losing the
/// session removes it together with the data it had loaded. This only guards
/// the screens; Django still checks every request.
class LoginRequired extends StatelessWidget {
  const LoginRequired({
    super.key,
    required this.title,
    required this.child,
    this.hasDrawer = true,
  });

  final String title;
  final Widget child;

  /// False for pages that show a back button instead of the drawer.
  final bool hasDrawer;

  @override
  Widget build(BuildContext context) {
    if (context.watch<SessionProvider>().isLoggedIn) return child;

    return Scaffold(
      appBar: PinjeminAppBar(title: title),
      drawer: hasDrawer ? const LeftDrawer() : null,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            children: [
              Text(
                'Masuk dulu untuk membuka halaman ini.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => openLogin(context),
                child: const Text('Masuk'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
