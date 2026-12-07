import 'package:pbp_django_auth/pbp_django_auth.dart';

import 'auth_service.dart';

/// Reads the Customer Care contact for the Bantuan screen. The number is set
/// in Django admin, so it never has to live in the app.
class HelpCenterApi {
  HelpCenterApi(this.request, {this.baseUrl = kBaseUrl});

  final CookieRequest request;
  final String baseUrl;

  /// The WhatsApp chat link, or null when Customer Care is turned off or the
  /// server cannot be reached. The rest of the screen is static, so a failure
  /// only hides the contact card instead of showing an error.
  Future<Uri?> fetchWhatsAppUrl() async {
    final dynamic data;
    try {
      data = await request.get('$baseUrl/bantuan/api/kontak/');
    } on Exception {
      return null;
    }
    if (data is! Map || data['status'] != true) return null;
    final link = data['whatsapp_url'];
    if (link is! String) return null;
    final uri = Uri.tryParse(link);
    // The button only ever opens a WhatsApp chat
    if (uri == null || uri.scheme != 'https' || uri.host != 'wa.me') {
      return null;
    }
    return uri;
  }
}
