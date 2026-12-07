import 'package:flutter/foundation.dart';

import '../models/profile.dart';
import 'auth_service.dart';

/// Local copy of the logged-in profile. The server stays the source of truth:
/// this is filled after login or session restore and replaced after each update.
class SessionProvider extends ChangeNotifier {
  Profile? _profile;

  Profile? get profile => _profile;

  bool get isLoggedIn => _profile != null;

  bool get isSeller => _profile?.isSeller ?? false;

  String get modeLabel => _profile?.modeLabel ?? 'Minjem';

  void setProfile(Profile profile) {
    _profile = profile;
    notifyListeners();
  }

  void clear() {
    _profile = null;
    notifyListeners();
  }

  /// Asks the server whether the session is still alive after a 401 or 403,
  /// since DRF also answers 403 for other reasons. Clears it when it is gone.
  Future<void> recheck(AuthService auth) async {
    try {
      final profile = await auth.restoreSession();
      if (profile == null) {
        clear();
      } else {
        setProfile(profile);
      }
    } on ApiException {
      // Unreachable server proves nothing about the session, so keep it
    }
  }
}
