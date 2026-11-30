import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/barang_api.dart';
import '../../services/session_provider.dart';

String barangStatusLabel(String status) => switch (status) {
  'aktif' => 'Aktif',
  'nonaktif' => 'Nonaktif',
  _ => 'Status belum diketahui',
};

class BarangPhoto extends StatelessWidget {
  const BarangPhoto({super.key, required this.url, required this.size});

  final Uri? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.image_outlined)),
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: url == null
            ? placeholder()
            : Image.network(
                url.toString(),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder(),
              ),
      ),
    );
  }
}

class BarangLoadError extends StatelessWidget {
  const BarangLoadError({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final expired =
        error is BarangApiException &&
        (error as BarangApiException).sessionExpired;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              error is ApiException
                  ? (error as ApiException).message
                  : 'Gagal memuat data barang.',
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: expired ? () => loginUlangBarang(context) : onRetry,
              child: Text(expired ? 'Masuk lagi' : 'Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> loginUlangBarang(BuildContext context) async {
  final session = context.read<SessionProvider>();
  await AuthService(context.read<CookieRequest>()).clearLocalSession();
  if (!context.mounted) return;
  session.clear();
  Navigator.of(context).popUntil((route) => route.isFirst);
}
