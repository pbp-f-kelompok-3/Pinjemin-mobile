import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import 'auth_service.dart';
import 'session_provider.dart';

Future<T> privateRequest<T>(
  BuildContext context,
  Future<T> Function() send,
) async {
  final session = context.read<SessionProvider>();
  if (!session.isLoggedIn) throw const SessionExpiredException();
  final revision = session.revision;
  final auth = AuthService(context.read<CookieRequest>());
  final navigator = Navigator.of(context);
  try {
    return await send();
  } on ApiException catch (error) {
    if (error.sessionExpired &&
        session.revision == revision &&
        navigator.mounted) {
      session.clear();
      navigator.popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(navigator.context)
          .showSnackBar(SnackBar(content: Text(error.message)));
      await auth.clearLocalSession();
    }
    rethrow;
  }
}
