import 'dart:async';

import 'package:flutter/material.dart';
import '../../services/private_request.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../../models/location.dart';
import '../../services/auth_service.dart';
import '../../services/location_api.dart';
import '../../widgets/left_drawer.dart';
import '../../widgets/pinjemin_app_bar.dart';
import 'location_map.dart';
import 'pickup_location_form.dart';

class SavedLocationsPage extends StatefulWidget {
  const SavedLocationsPage({super.key, this.api});

  final LocationApi? api;

  @override
  State<SavedLocationsPage> createState() => _SavedLocationsPageState();
}

class _SavedLocationsPageState extends State<SavedLocationsPage> {
  late Future<List<PickupLocation>> _locations;
  late final LocationApi _api;
  final TextEditingController _search = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  List<PickupLocation>? _items;
  bool _deleting = false;
  int? _selectedId;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? LocationApi(context.read<CookieRequest>());
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _load() {
    _locations = privateRequest(context, _api.savedLocations).then((list) {
      _items = List.of(list);
      return list;
    });
  }

  void _reload() => setState(_load);

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = value.trim().toLowerCase());
    });
  }

  Future<void> _openForm([PickupLocation? location]) async {
    final saved = await Navigator.of(context).push<PickupLocation>(
      MaterialPageRoute(
        builder: (_) => PickupLocationForm(api: _api, location: location),
      ),
    );
    if (mounted && saved != null) {
      _selectedId = saved.id;
      _reload();
    }
  }

  Future<void> _delete(PickupLocation location) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus lokasi?'),
        content: Text('Hapus ${location.label} dari lokasi tersimpan?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    // Optimistic UI update: remove immediately, restore on failure.
    final previous = List<PickupLocation>.from(_items ?? const []);
    setState(() {
      _deleting = true;
      _items = previous.where((item) => item.id != location.id).toList();
      if (_selectedId == location.id) _selectedId = null;
    });

    try {
      await privateRequest(context, () => _api.delete(location.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${location.label} dihapus.')),
      );
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _items = previous);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const PinjeminAppBar(title: 'Lokasi Saya'),
      drawer: const LeftDrawer(current: 'Lokasi Saya'),
      body: FutureBuilder<List<PickupLocation>>(
        future: _locations,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error is ApiException
                          ? error.message
                          : kBadResponseMessage,
                    ),
                    TextButton(
                      onPressed: _reload,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            );
          }
          final locations = _items ?? snapshot.data!;
          if (locations.isEmpty) {
            return const _EmptyLocations();
          }
          final filtered = _query.isEmpty
              ? locations
              : locations
                    .where(
                      (l) =>
                          l.label.toLowerCase().contains(_query) ||
                          l.address.toLowerCase().contains(_query),
                    )
                    .toList();
          final activeList = filtered.isEmpty ? locations : filtered;
          final selected = activeList.firstWhere(
            (location) => location.id == _selectedId,
            orElse: () => activeList.first,
          );

          Widget searchField() => Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Cari lokasi tersimpan…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          );

          Widget overviewWidget({required bool showListHeading}) =>
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _LocationOverview(
                  key: ValueKey(selected.id),
                  location: selected,
                  onEdit: _deleting ? null : () => _openForm(selected),
                  showListHeading: showListHeading,
                ),
              );

          Widget offlineBanner() => _api.lastLoadedFromCache
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Menampilkan lokasi tersimpan (offline). Tarik untuk menyegarkan.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink();

          Widget buildSwipeableTile(PickupLocation location) {
            final tile = _LocationTile(
              location: location,
              selected: location.id == selected.id,
              onSelect: _deleting
                  ? null
                  : () => setState(() => _selectedId = location.id),
              onEdit: _deleting ? null : () => _openForm(location),
              onDelete: _deleting ? null : () => _delete(location),
            );
            return Dismissible(
              key: ValueKey('dismiss-location-${location.id}'),
              direction: _deleting
                  ? DismissDirection.none
                  : DismissDirection.endToStart,
              background: Container(
                color: colors.error,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline, color: colors.onError),
                    const SizedBox(width: 6),
                    Text(
                      'Hapus',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: colors.onError,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              confirmDismiss: (_) async {
                await _delete(location);
                return false;
              },
              child: tile,
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 840) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          offlineBanner(),
                          searchField(),
                          Expanded(
                            child: filtered.isEmpty
                                ? const Center(
                                    child: Text('Lokasi tidak ditemukan.'),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.only(bottom: 16),
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, _) => const Divider(
                                      height: 1,
                                      indent: 56,
                                      endIndent: 20,
                                    ),
                                    itemBuilder: (context, index) =>
                                        buildSwipeableTile(filtered[index]),
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: overviewWidget(showListHeading: false),
                      ),
                    ),
                  ],
                );
              }

              return RefreshIndicator(
                onRefresh: () async {
                  _reload();
                  try {
                    await _locations;
                  } catch (_) {}
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: filtered.length + 3,
                  separatorBuilder: (_, index) => index < 3
                      ? const SizedBox.shrink()
                      : const Divider(height: 1, indent: 56, endIndent: 20),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return offlineBanner();
                    }
                    if (index == 1) {
                      return overviewWidget(showListHeading: true);
                    }
                    if (index == 2) {
                      return searchField();
                    }
                    return buildSwipeableTile(filtered[index - 3]);
                  },
                ),
              );
            },
          );
        },
      ),
      bottomNavigationBar: Material(
        color: colors.surface,
        shape: Border(top: BorderSide(color: colors.outlineVariant)),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _deleting ? null : _openForm,
            icon: const Icon(Icons.add),
            label: const Text('Tambah lokasi'),
          ),
        ),
      ),
    );
  }
}

class _LocationOverview extends StatelessWidget {
  const _LocationOverview({
    super.key,
    required this.location,
    required this.onEdit,
    this.showListHeading = true,
  });

  final PickupLocation location;
  final VoidCallback? onEdit;
  final bool showListHeading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: LocationMap(
            key: ValueKey(location.point),
            initialCenter: location.point,
            initialZoom: 16,
            point: location.point,
            height: 208,
            borderRadius: const BorderRadius.all(Radius.circular(16)),
            preview: true,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Titik penjemputan',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(location.label, style: theme.textTheme.headlineMedium),
                    if (location.address.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(location.address, style: theme.textTheme.bodyMedium),
                    ],
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Edit'),
              ),
            ],
          ),
        ),
        if (showListHeading) ...[
          const Divider(height: 1, indent: 20, endIndent: 20),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('Lokasi tersimpan', style: theme.textTheme.titleMedium),
          ),
        ],
      ],
    );
  }
}

enum _LocationAction { edit, delete }

class _LocationTile extends StatelessWidget {
  const _LocationTile({
    required this.location,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final PickupLocation location;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 20, right: 12),
      minTileHeight: 68,
      selected: selected,
      selectedColor: colors.onSurface,
      onTap: onSelect,
      leading: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (selected)
            Positioned(
              left: -20,
              child: Container(
                width: 3,
                height: 24,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(2),
                  ),
                ),
              ),
            ),
          Icon(
            selected ? Icons.location_on : Icons.location_on_outlined,
            color: selected ? colors.onSurface : colors.onSurfaceVariant,
          ),
        ],
      ),
      title: Text(
        location.label,
        style: selected
            ? theme.textTheme.titleMedium
            : theme.textTheme.bodyLarge,
      ),
      subtitle: location.address.isEmpty
          ? null
          : Text(
              location.address,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
      trailing: PopupMenuButton<_LocationAction>(
        icon: const Icon(Icons.more_horiz),
        tooltip: 'Opsi lokasi ${location.label}',
        enabled: onSelect != null,
        onSelected: (action) {
          switch (action) {
            case _LocationAction.edit:
              onEdit?.call();
            case _LocationAction.delete:
              onDelete?.call();
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: _LocationAction.edit,
            child: Text('Edit lokasi'),
          ),
          PopupMenuItem(
            value: _LocationAction.delete,
            child: Text('Hapus lokasi'),
          ),
        ],
      ),
    );
  }
}

class _EmptyLocations extends StatelessWidget {
  const _EmptyLocations();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_on_outlined, size: 36),
            const SizedBox(height: 16),
            Text(
              'Belum ada lokasi tersimpan',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            const Text(
              'Simpan titik penjemputan agar bisa dipilih saat menambahkan barang.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
