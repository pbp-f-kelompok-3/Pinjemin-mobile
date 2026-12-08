
import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import 'package:pinjemin_mobile/models/category.dart';
import 'package:pinjemin_mobile/models/barang.dart';
import 'package:pinjemin_mobile/services/barang_api.dart';
import 'package:pinjemin_mobile/services/private_request.dart';
import 'package:pinjemin_mobile/widgets/left_drawer.dart';
import 'package:pinjemin_mobile/widgets/pinjemin_app_bar.dart';

class KategoriBarangPage extends StatefulWidget {
  const KategoriBarangPage({
    super.key,
    required this.category,
  });

  final Category category;

  @override
  State<KategoriBarangPage> createState() =>
      _KategoriBarangPageState();
}

class _KategoriBarangPageState extends State<KategoriBarangPage> {
  late final BarangApi _api;
  late Future<List<Barang>> _items;

  @override
  void initState() {
    super.initState();

    _api = BarangApi(context.read<CookieRequest>());
    _items = _fetchItems();
  }

  Future<List<Barang>> _fetchItems() {
    return privateRequest(context, () async {
      final items = await _api.list();

      return items.where((item) {
        return item.kategoriNama.trim().toLowerCase() ==
            widget.category.name.trim().toLowerCase();
      }).toList();
    });
  }

  Future<void> _reload() async {
    final next = _fetchItems();

    setState(() {
      _items = next;
    });

    await next.then<void>(
          (_) {},
      onError: (Object _, StackTrace _) {},
    );
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PinjeminAppBar(
        title: widget.category.name,
      ),
      drawer: const LeftDrawer(
        current: 'Jelajahi Barang',
      ),
      body: FutureBuilder<List<Barang>>(
        future: _items,
        builder: (context, snapshot) {
          if (snapshot.connectionState ==
              ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 48,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 12),
                  Text('Error: ${snapshot.error}'),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _reload,
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            );
          }

          final items = snapshot.data ?? [];

          return RefreshIndicator(
            onRefresh: _reload,
            child: items.isEmpty
                ? ListView(
              physics:
              const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 200),
                Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 48,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Belum ada barang dalam kategori ini.',
                      ),
                    ],
                  ),
                ),
              ],
            )
                : ListView.builder(
              physics:
              const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];

                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.inventory_2_outlined,
                      size: 40,
                    ),
                    title: Text(item.nama),
                    subtitle: Text(
                      '${item.kategoriNama} · '
                          '${item.lokasiLabel}',
                    ),
                    trailing: Text(item.tarifLabel),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
