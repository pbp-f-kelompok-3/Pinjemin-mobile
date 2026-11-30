import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../services/auth_service.dart';

/// Opens the existing item form using the signed-in Django session.
class TambahBarangPage extends StatefulWidget {
  const TambahBarangPage({super.key});

  @override
  State<TambahBarangPage> createState() => _TambahBarangPageState();
}

class _TambahBarangPageState extends State<TambahBarangPage> {
  WebViewController? _controller;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _openForm();
  }

  Future<void> _openForm() async {
    try {
      final request = context.read<CookieRequest>();
      await request.init();
      final uri = Uri.parse(kBaseUrl);
      final cookieManager = WebViewCookieManager();
      for (final name in ['sessionid', 'csrftoken']) {
        final cookie = request.cookies[name];
        if (cookie != null && cookie.value.isNotEmpty) {
          await cookieManager.setCookie(
            WebViewCookie(
              name: name,
              value: cookie.value,
              domain: uri.host,
              path: '/',
            ),
          );
        }
      }
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted) setState(() => _loading = true);
            },
            onPageFinished: (_) {
              if (mounted) setState(() => _loading = false);
            },
            onWebResourceError: (error) {
              if (error.isForMainFrame == true && mounted) {
                setState(() {
                  _loading = false;
                  _error = 'Halaman belum dapat dibuka. Periksa koneksi dan coba lagi.';
                });
              }
            },
            onNavigationRequest: (navigation) {
              final target = Uri.tryParse(navigation.url);
              return target != null &&
                      target.scheme == uri.scheme &&
                      target.host == uri.host
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent;
            },
          ),
        );
      final platform = controller.platform;
      if (platform is AndroidWebViewController) {
        await platform.setOnShowFileSelector((params) async {
          final result = await FilePicker.pickFile(
            type: FileType.image,
          );
          final path = result?.path;
          return path == null ? <String>[] : [Uri.file(path).toString()];
        });
      }
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _error = null;
      });
      await controller.loadRequest(uri.resolve('/barang/tambah/'));
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Halaman belum dapat dibuka. Periksa koneksi dan coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tambah Barang')),
    body: _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        _loading = true;
                        _error = null;
                      });
                      _openForm();
                    },
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            ),
          )
        : Stack(
            children: [
              if (_controller != null) WebViewWidget(controller: _controller!),
              if (_loading) const LinearProgressIndicator(),
            ],
          ),
  );
}
