import 'package:flutter/material.dart';
import 'package:pinjemin_mobile/widgets/left_drawer.dart';
import 'package:pinjemin_mobile/widgets/pinjemin_app_bar.dart';
import 'package:pinjemin_mobile/services/category_api.dart';
import 'package:pinjemin_mobile/models/category.dart';
import 'kategori_barang_page.dart';

/// Modul: Manajemen Kategori & Browse
/// Penanggung jawab: Chelsea Stania Passikha (2506587876)
class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key});

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  late Future<List<Category>> categoriesFuture;

  final ApiClient apiClient = ApiClient();

  @override
  void initState() {
    super.initState();
    categoriesFuture = apiClient.getCategories();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const PinjeminAppBar(title: 'Jelajahi Barang'),
      drawer: const LeftDrawer(current: 'Jelajahi Barang'),

      body: FutureBuilder<List<Category>>(
        future: categoriesFuture,

        builder: (context, snapshot) {

          if (snapshot.connectionState == ConnectionState.waiting) {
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
                    size: 64,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 16),
                  Text('Error: ${snapshot.error}'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        categoriesFuture = apiClient.getCategories();
                      });
                    },
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            );
          }

          final categories = snapshot.data ?? [];

          if (categories.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.category,
                    size: 64,
                    color: Colors.white,
                  ),
                  SizedBox(height: 16),
                  Text('Belum ada kategori tersedia.'),
                ],
              ),
            );
          }

          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate:
            const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.2,
            ),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              final category = categories[index];

              return Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => KategoriBarangPage(
                          category: category,
                        ),
                      ),
                    );
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (category.iconUrl != null &&
                          category.iconUrl!.isNotEmpty)
                        Image.network(
                          category.iconUrl!,
                          width: 60,
                          height: 60,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.category,
                              size: 60,
                              color: Colors.white,
                            );
                          },
                        )
                      else
                        const Icon(
                          Icons.category,
                          size: 60,
                          color: Colors.white,
                        ),

                      const SizedBox(height: 12),

                      Text(
                        category.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
