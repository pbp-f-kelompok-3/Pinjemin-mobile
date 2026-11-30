import 'package:flutter/material.dart';

import '../../models/barang.dart';
import '../../services/barang_api.dart';
import 'barang_widgets.dart';
import 'tambah_barang_page.dart';

class DetailBarangPage extends StatefulWidget {
  const DetailBarangPage({
    super.key,
    required this.barang,
    required this.api,
    required this.onChanged,
  });

  final Barang barang;
  final BarangApi api;
  final VoidCallback onChanged;

  @override
  State<DetailBarangPage> createState() => _DetailBarangPageState();
}

class _DetailBarangPageState extends State<DetailBarangPage> {
  late Future<Barang> _detail;
  bool _deleting = false;
  BarangApiException? _error;

  @override
  void initState() {
    super.initState();
    _detail = widget.api.detail(widget.barang.id);
  }

  void _retry() => setState(() {
    _error = null;
    _detail = widget.api.detail(widget.barang.id);
  });

  Future<void> _edit(Barang item) async {
    final result = await Navigator.of(context).push<Barang>(
      MaterialPageRoute(
        builder: (_) => TambahBarangPage(barang: item, api: widget.api),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _error = null;
      _detail = Future.value(result);
    });
    widget.onChanged();
  }

  Future<void> _delete(Barang item) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus barang?'),
        content: Text('Hapus “${item.nama}” dari Barang Saya?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _deleting) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.api.delete(item.id);
      if (!mounted) return;
      widget.onChanged();
      Navigator.pop(context);
    } on BarangApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _deleting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Detail Barang')),
        body: FutureBuilder<Barang>(
          future: _detail,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final item = snapshot.data;
            if (item == null) {
              return BarangLoadError(error: snapshot.error, onRetry: _retry);
            }
            final error = _error;
            final allowActions = !_deleting && error?.sessionExpired != true;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(child: BarangPhoto(url: item.foto, size: 200)),
                const SizedBox(height: 16),
                Text(item.nama, style: theme.textTheme.headlineSmall),
                Text('${item.tarifLabel} · ${barangStatusLabel(item.status)}'),
                const Divider(height: 28),
                Text('Kategori: ${item.kategoriNama}'),
                Text('Lokasi: ${item.lokasiLabel}'),
                const SizedBox(height: 16),
                Text('Deskripsi', style: theme.textTheme.titleMedium),
                Text(item.deskripsi),
                const SizedBox(height: 24),
                if (error != null) ...[
                  Text(
                    error.message,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  if (error.sessionExpired)
                    TextButton(
                      onPressed: () => loginUlangBarang(context),
                      child: const Text('Masuk lagi'),
                    )
                  else if (error.statusCode == 409 || error.statusCode == 404)
                    TextButton(
                      onPressed: _retry,
                      child: const Text('Muat ulang detail'),
                    ),
                ],
                if (!item.bisaEdit || !item.bisaHapus)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      !item.bisaEdit
                          ? 'Barang dengan pesanan terkonfirmasi tidak bisa diedit atau dihapus.'
                          : 'Barang dengan draft atau riwayat pesanan tidak bisa dihapus.',
                    ),
                  ),
                FilledButton.icon(
                  onPressed: allowActions && item.bisaEdit
                      ? () => _edit(item)
                      : null,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit Barang'),
                ),
                OutlinedButton.icon(
                  onPressed: allowActions && item.bisaHapus
                      ? () => _delete(item)
                      : null,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(_deleting ? 'Menghapus…' : 'Hapus Barang'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
