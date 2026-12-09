import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../screens/barang/daftar_barang_page.dart';
import '../screens/login_screen.dart';
import '../screens/lokasi/pickup_route_card.dart';
import '../screens/transaksi/checkout_page.dart';
import '../services/auth_service.dart';
import '../services/public_area.dart';
import '../services/route_service.dart';
import '../services/session_provider.dart';

import 'catalog_actions.dart';
import 'catalog_api.dart';
import 'catalog_models.dart';
import 'catalog_photo.dart';

class CatalogDetail extends StatefulWidget {
  const CatalogDetail({
    super.key,
    required this.api,
    required this.id,
    this.promptLogin = false,
    this.login,
    this.locateUser,
    this.loadRoute,
  });

  final CatalogApi api;
  final int id;
  final bool promptLogin;
  final Future<void> Function(BuildContext)? login;
  final Future<LatLng> Function()? locateUser;
  final Future<ShortestRoute> Function(LatLng origin, LatLng destination)?
  loadRoute;

  @override
  State<CatalogDetail> createState() => _CatalogDetailState();
}

class _CatalogDetailState extends State<CatalogDetail> {
  late Future<CatalogItem> _item = widget.api.detail(widget.id);
  bool _promptHandled = false;
  bool _openingLogin = false;
  bool _openingSchedule = false;
  int? _actionsRevision;
  Future<CatalogActions>? _actions;
  Future<CatalogPickupMap?>? _pickupMap;
  bool? _pickupMapSignedIn;
  int? _pickupMapRevision;

  void _ensurePickupMap(CatalogItem item, bool signedIn, int? revision) {
    if (!widget.api.supportsWebPickupFallback) return;
    final hasCompletePublicMap =
        item.lokasiPeta != null && item.lokasiPeta!.label != null;
    if (hasCompletePublicMap && !signedIn) return;
    if (_pickupMap != null &&
        _pickupMapSignedIn == signedIn &&
        _pickupMapRevision == revision) {
      return;
    }
    _pickupMapSignedIn = signedIn;
    _pickupMapRevision = revision;
    final cookieRequest = signedIn ? context.read<CookieRequest?>() : null;
    _pickupMap = widget.api
        .pickupMap(widget.id, session: cookieRequest)
        .catchError((_) => null);
  }

  Future<CatalogActions> _readActions() async {
    try {
      return await widget.api.actions(context.read<CookieRequest>(), widget.id);
    } on CatalogException catch (error) {
      throw ApiException(error.message);
    }
  }

  Future<void> _restoreLogin() async {
    final session = context.read<SessionProvider>();
    final auth = AuthService(context.read<CookieRequest>());
    final revision = session.revision;
    try {
      await auth.clearLocalSession();
    } on Exception {
      _notify('Sesi lama gagal dibersihkan. Coba lagi.');
      return;
    }
    if (!mounted || session.revision != revision) return;
    session.clear();
    await _openLogin();
  }

  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openSchedule(CatalogItem item, {String? areaLabel}) async {
    if (_openingSchedule || ModalRoute.of(context)?.isCurrent != true) return;
    final session = context.read<SessionProvider>();
    final revision = session.revision;
    bool current() =>
        mounted && session.isLoggedIn && session.revision == revision;

    Future<bool> canContinue() async {
      if (!current()) return false;
      try {
        final actions = await _readActions();
        return current() && actions.canOpenSchedulePreview;
      } on SessionExpiredException catch (error) {
        if (current()) {
          setState(() {
            _actions = Future<CatalogActions>.error(error)..ignore();
          });
        }
        return false;
      }
    }

    _openingSchedule = true;
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Ajukan Peminjaman Barang'),
          content: SingleChildScrollView(
            child: Text(
              '${item.nama}\n${item.jenisLabel} · ${item.tarifLabel}\n'
              '${areaLabel ?? item.areaLabel}\n\nKontak tetap terlindungi. '
              'Pilih jadwal sebelum menyimpan draft pesanan.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lanjutkan ke Jadwal'),
            ),
          ],
        ),
      );
      if (accepted != true || !current()) return;
      final latest = await widget.api.detail(widget.id);
      if (!current()) return;
      final allowed =
          latest.ketersediaan == CatalogAvailability.tersedia &&
          await canContinue();
      if (!mounted || !current() || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (!allowed) {
        _notify('Barang ini tidak bisa dipinjam saat ini.');
        setState(() {
          _item = Future.value(latest);
          _actions = _readActions()..ignore();
        });
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CheckoutPage(item: latest, canContinue: canContinue),
        ),
      );
    } on CatalogException catch (error) {
      if (!current()) return;
      if (error.status == 404) {
        setState(() {
          _item = Future<CatalogItem>.error(error)..ignore();
        });
      } else {
        _notify(error.message);
      }
    } on ApiException catch (error) {
      _notify(error.message);
    } finally {
      _openingSchedule = false;
    }
  }

  Future<void> _openLogin() async {
    if (_openingLogin ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        context.read<SessionProvider?>()?.isLoggedIn == true) {
      return;
    }
    _openingLogin = true;
    try {
      await (widget.login ?? openLogin)(context);
    } finally {
      _openingLogin = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = context.watch<SessionProvider?>();
    final signedIn = session?.isLoggedIn ?? false;
    if (signedIn) {
      if (_actionsRevision != session!.revision) {
        final refresh =
            _actionsRevision != null || _promptHandled || _openingLogin;
        _actionsRevision = session.revision;
        if (refresh) _item = widget.api.detail(widget.id)..ignore();
        _actions = _readActions()..ignore();
      }
    } else {
      _actions = null;
      _actionsRevision = null;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Detail barang')),
      body: SafeArea(
        child: FutureBuilder<CatalogItem>(
          future: _item,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final item = snapshot.data;
            if (item == null) {
              final error = snapshot.error;
              final missing = error is CatalogException && error.status == 404;
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        missing
                            ? 'Barang ini tidak ditemukan.'
                            : error is CatalogException
                            ? error.message
                            : 'Detail gagal dimuat.',
                        textAlign: TextAlign.center,
                      ),
                      if (!missing)
                        TextButton(
                          onPressed: () => setState(() {
                            _item = widget.api.detail(widget.id);
                          }),
                          child: const Text('Coba lagi'),
                        ),
                    ],
                  ),
                ),
              );
            }
            final isAvailable =
                item.ketersediaan == CatalogAvailability.tersedia;
            if (widget.promptLogin && !_promptHandled) {
              _promptHandled = true;
              if (isAvailable && !signedIn) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _openLogin();
                });
              }
            }
            _ensurePickupMap(item, signedIn, session?.revision);
            return FutureBuilder<CatalogPickupMap?>(
              future: _pickupMap,
              builder: (context, pickupSnapshot) {
                final pickupMap = pickupSnapshot.data ?? item.lokasiPeta;
                final loadingPickupMap =
                    _pickupMap != null &&
                    pickupMap == null &&
                    pickupSnapshot.connectionState != ConnectionState.done;
                final publicArea =
                    item.areaPenjemputan ??
                    item.lokasiPeta?.label ??
                    (pickupMap != null
                        ? resolvePublicAreaFromPoint(pickupMap.point)
                        : null);
                final displayArea =
                    publicArea ??
                    (loadingPickupMap
                        ? 'Memuat area…'
                        : 'Area belum tersedia');

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CatalogPhoto(api: widget.api, uri: item.foto, large: true),
                      const SizedBox(height: 20),
                      Text(item.nama, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      Text(item.tarifLabel, style: theme.textTheme.titleMedium),
                      Text(
                        '${item.kategoriNama} · ${item.jenisLabel} · ${item.ketersediaan.label}',
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 20),
                          const SizedBox(width: 6),
                          Expanded(child: Text(displayArea)),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Deskripsi & Kondisi Barang',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        item.deskripsi!.trim().isEmpty
                            ? 'Belum ada deskripsi.'
                            : item.deskripsi!,
                      ),
                      if (pickupMap != null) ...[
                        const SizedBox(height: 20),
                        PickupRouteCard(
                          pickupMap: pickupMap,
                          areaTitle: publicArea,
                          autoActivateLocation:
                              widget.locateUser != null ||
                              widget.api.supportsAutoLocation,
                          locateUser: widget.locateUser,
                          loadRoute: widget.loadRoute,
                        ),
                      ] else if (loadingPickupMap) ...[
                        const SizedBox(height: 20),
                        const _CatalogLocationLoadingCard(),
                      ],
                      const SizedBox(height: 16),
                      _CatalogOwnerCard(api: widget.api, item: item),
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.lock_outline),
                          title: Text('Kontak WhatsApp Terlindungi'),
                          subtitle: Text(
                            'Kontak diberikan kepada pihak yang berhak setelah syarat pesanan terpenuhi.',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (!isAvailable)
                        const Text(
                          'Barang sedang dipinjam. Silakan periksa kembali nanti.',
                        ),
                      if (!signedIn && isAvailable)
                        FilledButton(
                          onPressed: _openLogin,
                          child: Text(item.loginLabel),
                        ),
                      if (signedIn)
                        FutureBuilder<CatalogActions>(
                          key: ValueKey(_actionsRevision),
                          future: _actions,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState !=
                                ConnectionState.done) {
                              return const LinearProgressIndicator();
                            }
                            final actions = snapshot.data;
                            if (actions == null) {
                              final error = snapshot.error;
                              final expired = error is SessionExpiredException;
                              return Column(
                                children: [
                                  Text(
                                    error is ApiException
                                        ? error.message
                                        : 'Aksi barang gagal dimuat.',
                                  ),
                                  TextButton(
                                    onPressed: expired
                                        ? _restoreLogin
                                        : () => setState(() {
                                            _item = widget.api.detail(widget.id)
                                              ..ignore();
                                            _actions = _readActions()..ignore();
                                            _pickupMap = null;
                                          }),
                                    child: Text(
                                      expired
                                          ? 'Masuk lagi'
                                          : 'Muat ulang detail',
                                    ),
                                  ),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (actions.isOwner) ...[
                                  const Text('Ini barangmu.'),
                                  OutlinedButton(
                                    onPressed: () => requireSession(
                                      context,
                                      () => Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const DaftarBarangPage(),
                                        ),
                                      ),
                                    ),
                                    child: const Text('Kelola di Barang Saya'),
                                  ),
                                ] else if (isAvailable &&
                                    actions.canOpenSchedulePreview)
                                  FilledButton(
                                    onPressed: () => _openSchedule(
                                      item,
                                      areaLabel: displayArea,
                                    ),
                                    child: Text(
                                      item.jenisPenawaran == 'gratis'
                                          ? 'Pinjam Barang Gratis'
                                          : 'Sewa Barang Sekarang',
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CatalogOwnerCard extends StatelessWidget {
  const _CatalogOwnerCard({required this.api, required this.item});

  final CatalogApi api;
  final CatalogItem item;

  @override
  Widget build(BuildContext context) {
    final owner = item.pemilik;
    final name = item.namaPemilikPublik;
    final rating = owner?.rating?.toStringAsFixed(1).replaceFirst('.', ',');
    final reviews = switch (owner?.jumlahUlasan) {
      null => 'Ulasan belum tersedia',
      0 => 'Belum ada ulasan',
      final count =>
        rating == null ? '$count ulasan' : 'Rating $rating/5 · $count ulasan',
    };
    return Card(
      child: ListTile(
        leading: ExcludeSemantics(
          child: CatalogPhoto.avatar(
            api: api,
            uri: owner?.foto,
            avatarFallback: name == null
                ? const Icon(Icons.person_outline)
                : Text(name.characters.first.toUpperCase()),
          ),
        ),
        title: const Text('Pemilik Barang'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(name ?? 'Pemilik barang'), Text(reviews)],
        ),
      ),
    );
  }
}

class _CatalogLocationLoadingCard extends StatelessWidget {
  const _CatalogLocationLoadingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Memuat peta lokasi penjemputan...',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
