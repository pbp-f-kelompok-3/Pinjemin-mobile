import 'package:flutter/material.dart';

import '../../services/private_request.dart';

import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../../models/barang.dart';
import '../../services/barang_api.dart';
import '../../widgets/left_drawer.dart';
import '../../widgets/pinjemin_app_bar.dart';
import 'barang_widgets.dart';
import 'detail_barang_page.dart';
import 'tambah_barang_page.dart';

class DaftarBarangPage extends StatefulWidget {
  const DaftarBarangPage({super.key, this.api});

  final BarangApi? api;

  @override
  State<DaftarBarangPage> createState() => _DaftarBarangPageState();
}

class _DaftarBarangPageState extends State<DaftarBarangPage> {
  late final BarangApi _api;
  late Future<List<Barang>> _items;
  Future<void>? _loading;
  bool _reloadAfterCurrent = false;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? BarangApi(context.read<CookieRequest>());
    _load();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _load({bool afterChange = false}) {
    if (_loading case final current?) {
      _reloadAfterCurrent |= afterChange;
      return current;
    }
    return _loading = _loadItems();
  }

  Future<void> _loadItems() async {
    do {
      if (!mounted) break;
      _reloadAfterCurrent = false;
      final next = privateRequest(context, _api.list);
      setState(() {
        _items = next;
      });
      await next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    } while (mounted && _reloadAfterCurrent);
    _loading = null;
  }

  Future<void> _add() async {
    final result = await Navigator.of(context).push<Barang>(
      MaterialPageRoute(builder: (_) => TambahBarangPage(api: _api)),
    );
    if (result != null && mounted) await _load(afterChange: true);
  }

  void _openDetail(Barang item) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DetailBarangPage(
          barang: item,
          api: _api,
          onChanged: () {
            if (mounted) _load(afterChange: true);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PinjeminAppBar(title: 'Barang Saya', onSewakan: _add),
      drawer: LeftDrawer(current: 'Barang Saya', onTambahBarang: _add),
      body: FutureBuilder<List<Barang>>(
        future: _items,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError &&
              snapshot.connectionState == ConnectionState.done) {
            return BarangLoadError(error: snapshot.error, onRetry: _load);
          }
          final items = snapshot.data ?? const [];
          return LayoutBuilder(
            builder: (context, constraints) => RefreshIndicator(
              onRefresh: _load,
              child: items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: constraints.maxHeight,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 48,
                                ),
                                const SizedBox(height: 12),
                                const Text('Belum ada barang'),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: _add,
                                  child: const Text('Tambah barang pertama'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Card(
                          child: ListTile(
                            onTap: () => _openDetail(item),
                            leading: BarangPhoto(url: item.foto, size: 48),
                            title: Text(item.nama),
                            subtitle: Text(
                              '${item.kategoriNama} · ${item.lokasiLabel}\n'
                              '${barangStatusLabel(item.status)}',
                            ),
                            isThreeLine: true,
                            trailing: Text(item.tarifLabel),
                          ),
                        );
                      },
                    ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Barang'),
      ),
    );
  }
}
