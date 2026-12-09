import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/barang/daftar_barang_page.dart';
import '../screens/login_screen.dart';
import '../screens/lokasi/location_map.dart';
import '../screens/transaksi/checkout_page.dart';
import '../services/auth_service.dart';
import '../services/device_location.dart';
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
                final displayArea =
                    pickupMap?.label ??
                    item.areaPenjemputan ??
                    'Area belum tersedia';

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
                        _CatalogLocationCard(
                          pickupMap: pickupMap,
                          fallbackArea: item.areaPenjemputan,
                          autoActivateLocation:
                              widget.locateUser != null ||
                              widget.api.supportsWebPickupFallback,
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

class _CatalogLocationCard extends StatefulWidget {
  const _CatalogLocationCard({
    required this.pickupMap,
    this.fallbackArea,
    required this.autoActivateLocation,
    this.locateUser,
    this.loadRoute,
  });

  final CatalogPickupMap pickupMap;
  final String? fallbackArea;
  final bool autoActivateLocation;
  final Future<LatLng> Function()? locateUser;
  final Future<ShortestRoute> Function(LatLng origin, LatLng destination)?
  loadRoute;

  @override
  State<_CatalogLocationCard> createState() => _CatalogLocationCardState();
}

class _CatalogLocationCardState extends State<_CatalogLocationCard> {
  static const _routeBlue = Color(0xFF2563EB);
  late final RouteService _routeService = RouteService();
  LatLng? _userLocation;
  ShortestRoute? _route;
  bool _locating = false;
  bool _routing = false;
  String? _locationError;
  bool _gpsDisabled = false;
  bool _stepsExpanded = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.autoActivateLocation) {
      final cached = widget.locateUser == null ? cachedDeviceLocation : null;
      if (cached != null) {
        _userLocation = cached;
        _computeRoute(cached, widget.pickupMap.point);
      } else {
        _activateLocationAndRoute();
      }
    }
  }

  @override
  void didUpdateWidget(covariant _CatalogLocationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickupMap.point != widget.pickupMap.point) {
      final current = _userLocation;
      if (current != null) {
        _computeRoute(current, widget.pickupMap.point);
      } else if (widget.autoActivateLocation) {
        _activateLocationAndRoute();
      }
    }
  }

  @override
  void dispose() {
    _routeService.close();
    super.dispose();
  }

  Future<void> _activateLocationAndRoute() async {
    final requestId = ++_requestId;
    setState(() {
      _locating = true;
      _locationError = null;
      _gpsDisabled = false;
    });
    try {
      final point = await (widget.locateUser ?? currentDeviceLocation)();
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _userLocation = point;
        _locating = false;
      });
      await _computeRoute(point, widget.pickupMap.point, requestId: requestId);
    } on ApiException catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _locating = false;
        _locationError = error.message;
        _gpsDisabled = error.message.toLowerCase().contains('layanan lokasi');
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _locating = false;
        _locationError =
            'Lokasi belum dapat dideteksi. Pastikan izin lokasi aktif, lalu coba lagi.';
      });
    }
  }

  Future<void> _computeRoute(
    LatLng origin,
    LatLng destination, {
    int? requestId,
  }) async {
    final activeId = requestId ?? ++_requestId;
    setState(() {
      _routing = true;
    });
    try {
      final route = await (widget.loadRoute ?? _routeService.findShortestPath)(
        origin,
        destination,
      );
      if (!mounted || activeId != _requestId) return;
      setState(() {
        _route = route;
        _routing = false;
      });
    } catch (_) {
      if (!mounted || activeId != _requestId) return;
      final fallback = RouteService.computeLocalDijkstraRoute(
        origin,
        destination,
      );
      setState(() {
        _route = fallback;
        _routing = false;
      });
    }
  }

  Future<void> _openGoogleMaps() async {
    final lat = widget.pickupMap.point.latitude;
    final lng = widget.pickupMap.point.longitude;
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$lat,$lng',
    });
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pickupMap = widget.pickupMap;
    final areaName =
        pickupMap.label ?? widget.fallbackArea ?? 'Area perkiraan penjemputan';
    final route = _route;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 20,
                  color: colors.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Titik Lokasi Penjemputan',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              areaName,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MapLegendItem(
                  indicator: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: _routeBlue,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                  label: 'Lokasimu',
                ),
                _MapLegendItem(
                  indicator: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF141414),
                        width: 1.5,
                      ),
                    ),
                  ),
                  label: 'Lokasi Barang',
                ),
                if (route != null)
                  _MapLegendItem(
                    indicator: Container(
                      width: 16,
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: _routeBlue,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    label: 'Rute terpendek',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LocationMap(
              key: ValueKey(
                '${pickupMap.point.latitude},${pickupMap.point.longitude}_'
                '${_userLocation?.latitude},${_userLocation?.longitude}_'
                '${route?.points.length ?? 0}',
              ),
              initialCenter: pickupMap.point,
              initialZoom: 15,
              point: pickupMap.point,
              destinationLabel: 'Lokasi Barang',
              originPoint: _userLocation,
              originLabel: 'Lokasimu',
              routePoints: route?.points ?? const [],
              radiusMeters: pickupMap.isApproximate ? 250 : null,
              height: 250,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              interactiveRoute: true,
            ),
            const SizedBox(height: 12),
            if (_locating || _routing)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _locating
                            ? 'Mengaktifkan lokasimu untuk rute terpendek...'
                            : 'Menghitung rute terpendek menuju lokasi barang...',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (route != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _RouteMetricChip(
                                icon: Icons.route_outlined,
                                text: 'Jarak ${route.formattedDistance}',
                              ),
                              _RouteMetricChip(
                                icon: Icons.schedule_outlined,
                                text: route.formattedDuration,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _activateLocationAndRoute,
                          tooltip: 'Perbarui lokasi & rute',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.my_location, size: 18),
                        ),
                      ],
                    ),
                    if (route.steps.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(
                          () => _stepsExpanded = !_stepsExpanded,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                _stepsExpanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _stepsExpanded
                                      ? 'Sembunyikan petunjuk arah'
                                      : 'Lihat petunjuk arah (${route.steps.length} langkah)',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_stepsExpanded) ...[
                        const Divider(height: 12),
                        for (var i = 0; i < route.steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: route.steps[i].isArrival
                                        ? colors.primary
                                        : colors.surfaceContainerHighest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    route.steps[i].isArrival
                                        ? '●'
                                        : '${i + 1}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: route.steps[i].isArrival
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    route.steps[i].instruction,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                                if (route.steps[i].distanceMeters > 0) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    formatRouteDistance(
                                      route.steps[i].distanceMeters,
                                    ),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ] else if (_locationError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _locationError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _activateLocationAndRoute,
                          icon: const Icon(Icons.my_location, size: 16),
                          label: const Text('Aktifkan Lokasi & Rute'),
                        ),
                        if (_gpsDisabled)
                          OutlinedButton.icon(
                            onPressed: () async {
                              await openDeviceLocationSettings();
                            },
                            icon: const Icon(Icons.settings_outlined, size: 16),
                            label: const Text('Pengaturan Lokasi'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _activateLocationAndRoute,
                  icon: const Icon(Icons.alt_route, size: 18),
                  label: const Text('Tampilkan rute dari lokasimu'),
                ),
              ),
            const SizedBox(height: 10),
            if (pickupMap.isApproximate)
              Text(
                'Peta menampilkan area perkiraan barang. Titik dan alamat '
                'lengkap tersedia setelah pesanan dikonfirmasi, hanya untuk '
                'pemilik dan peminjam terkait.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                'Titik lokasi lengkap tersedia untuk pemilik dan peminjam '
                'dengan pesanan terkonfirmasi.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _openGoogleMaps,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Buka di Google Maps'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapLegendItem extends StatelessWidget {
  const _MapLegendItem({required this.indicator, required this.label});

  final Widget indicator;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        indicator,
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RouteMetricChip extends StatelessWidget {
  const _RouteMetricChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.onSurface),
          const SizedBox(width: 5),
          Text(
            text,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
