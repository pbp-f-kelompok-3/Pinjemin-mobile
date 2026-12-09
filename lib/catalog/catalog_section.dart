import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../services/device_location.dart';
import '../services/public_area.dart';
import '../services/route_service.dart';
import '../services/session_provider.dart';

import 'catalog_api.dart';
import 'catalog_detail.dart';
import 'catalog_models.dart';
import 'catalog_photo.dart';

class CatalogSection extends StatefulWidget {
  const CatalogSection({super.key, this.api, this.login});

  final CatalogApi? api;
  final Future<void> Function(BuildContext)? login;

  @override
  CatalogSectionState createState() => CatalogSectionState();
}

class CatalogSectionState extends State<CatalogSection>
    with AutomaticKeepAliveClientMixin<CatalogSection> {
  static const _batchSize = 4;
  late CatalogApi _api;
  final _search = TextEditingController();
  CatalogFilter _filter = const CatalogFilter();
  String? _searchError;
  CatalogPage? _page;
  int _offset = 0;
  int _number = 1;
  int _generation = 0;
  bool _loading = false;
  String? _error;
  int _retryPage = 1;
  bool _retryFromEnd = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? CatalogApi();
    refresh();
  }

  @override
  void didUpdateWidget(CatalogSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api == widget.api) return;
    if (oldWidget.api == null) _api.close();
    _api = widget.api ?? CatalogApi();
    _page = null;
    refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> refresh() => _load(1);

  void _applyFilter(CatalogFilter filter) {
    _search.text = filter.query;
    if (filter == _filter && _searchError == null) return;
    final changed = filter != _filter;
    setState(() {
      _searchError = null;
      if (!changed) return;
      _filter = filter;
      _page = null;
      _offset = 0;
      _number = 1;
    });
    if (changed) refresh();
  }

  CatalogFilter _withSearch() => CatalogFilter(
    query: _search.text.trim(),
    categoryId: _filter.categoryId,
    priceType: _filter.priceType,
    minPrice: _filter.minPrice,
    maxPrice: _filter.maxPrice,
    sort: _filter.sort,
  );

  bool _validateSearch(String query) {
    final valid = query.runes.length <= 200 && !query.contains('\u0000');
    if (!valid) {
      setState(
        () => _searchError = 'Gunakan teks yang valid, maksimal 200 karakter.',
      );
    }
    return valid;
  }

  void _submitSearch() {
    final filter = _withSearch();
    if (!_validateSearch(filter.query)) return;
    FocusScope.of(context).unfocus();
    _applyFilter(filter);
  }

  Future<void> _openFilters() async {
    final initial = _withSearch();
    if (!_validateSearch(initial.query)) return;
    FocusScope.of(context).unfocus();
    final api = _api;
    final filter = await showDialog<CatalogFilter>(
      context: context,
      builder: (_) => _CatalogFilterDialog(api: api, initial: initial),
    );
    if (!mounted || _api != api || filter == null) return;
    _applyFilter(filter);
  }

  Future<void> _load(int number, {bool fromEnd = false}) async {
    final filter = _filter;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _retryPage = number;
      _retryFromEnd = fromEnd;
    });
    try {
      final page = await _api.list(page: number, filter: filter);
      if (!mounted || generation != _generation) return;
      setState(() {
        _offset = fromEnd && page.results.isNotEmpty
            ? ((page.results.length - 1) ~/ _batchSize) * _batchSize
            : 0;
        _number = number;
        _page = page;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        if (error is CatalogFiltersUnavailable) _page = null;
        _error = error is CatalogException
            ? error.message
            : 'Katalog gagal dimuat.';
      });
    }
  }

  void _openDetail(CatalogItem item, {bool promptLogin = false}) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogDetail(
          api: _api,
          id: item.id,
          promptLogin: promptLogin,
          login: widget.login,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final signedIn = context.watch<SessionProvider?>()?.isLoggedIn ?? false;
    final page = _page;
    final back = page?.previous;
    final next = page?.next;
    final count = page?.results.length ?? 0;
    final localNext = _offset + _batchSize < count;
    final hasNext = localNext || (next != null && next > _number);
    final hasBack = _offset > 0 || (back != null && back < _number);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = theme.extension<PinjeminColors>() ?? PinjeminColors.light;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Katalog barang',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (page != null)
                    Text(
                      '$count barang tersedia',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: brand.mutedText,
                      ),
                    ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: IconButton(
                tooltip: 'Muat ulang katalog',
                onPressed: _loading ? null : refresh,
                icon: const Icon(Icons.refresh, size: 20),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('catalog-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _submitSearch(),
          onChanged: (_) {
            if (_searchError != null) setState(() => _searchError = null);
          },
          decoration: InputDecoration(
            labelText: 'Cari barang',
            hintText: 'Kamera, kalkulator, tripod…',
            errorText: _searchError,
            filled: true,
            fillColor: colors.surface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.outlineVariant),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            suffixIcon: IconButton(
              tooltip: 'Cari di katalog',
              onPressed: _submitSearch,
              icon: const Icon(Icons.search),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _openFilters,
              style: OutlinedButton.styleFrom(
                backgroundColor: _filter.isActive
                    ? brand.softYellow.withValues(alpha: 0.45)
                    : colors.surface,
                side: BorderSide(
                  color: _filter.isActive
                      ? colors.onSurface
                      : colors.outlineVariant,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('Filter & urutan'),
            ),
            if (_filter.isActive)
              TextButton(
                onPressed: () => _applyFilter(const CatalogFilter()),
                child: const Text('Reset filter'),
              ),
          ],
        ),
        if (_loading) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_error!),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => _load(_retryPage, fromEnd: _retryFromEnd),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        ],
        if (page != null) ...[
          const SizedBox(height: 12),
          if (count == 0)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                _filter.isActive
                    ? 'Tidak ada barang yang cocok dengan filter.'
                    : 'Belum ada barang di katalog.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: brand.mutedText,
                ),
              ),
            ),
          for (final item in page.results.skip(_offset).take(_batchSize))
            _CatalogItemCard(
              key: ValueKey(item.id),
              item: item,
              api: _api,
              signedIn: signedIn,
              brand: brand,
              onTap: () => _openDetail(item),
              onLoginPrompt: () => _openDetail(item, promptLogin: true),
            ),
          if (hasBack || hasNext)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasBack)
                    OutlinedButton.icon(
                      onPressed: _loading
                          ? null
                          : () {
                              if (_offset > 0) {
                                setState(() => _offset -= _batchSize);
                              } else {
                                _load(back!, fromEnd: true);
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: colors.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.chevron_left, size: 18),
                      label: const Text('Sebelumnya'),
                    ),
                  if (hasNext)
                    OutlinedButton(
                      onPressed: _loading
                          ? null
                          : () {
                              if (localNext) {
                                setState(() => _offset += _batchSize);
                              } else {
                                _load(next!);
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: colors.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Selanjutnya'),
                          SizedBox(width: 4),
                          Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _CatalogItemCard extends StatelessWidget {
  const _CatalogItemCard({
    super.key,
    required this.item,
    required this.api,
    required this.signedIn,
    required this.brand,
    required this.onTap,
    required this.onLoginPrompt,
  });

  final CatalogItem item;
  final CatalogApi api;
  final bool signedIn;
  final PinjeminColors brand;
  final VoidCallback onTap;
  final VoidCallback onLoginPrompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final available = item.ketersediaan == CatalogAvailability.tersedia;
    final statusBg = available ? colors.tertiaryContainer : brand.fieldFill;
    final statusFg = available ? brand.positive : brand.mutedText;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: CatalogPhoto(api: api, uri: item.foto, large: false),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: brand.fieldFill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                item.kategoriNama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: brand.warmText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                item.ketersediaan.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: statusFg,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.nama,
                          style: theme.textTheme.titleLarge,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (item.pemilikNamaSingkat case final name?) ...[
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              text: 'Pemilik: ',
                              children: [
                                TextSpan(
                                  text: name,
                                  style: TextStyle(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: brand.mutedText,
                            ),
                          ),
                        ],
                        if (item.ringkasan.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            item.ringkasan,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: brand.warmText,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        _CatalogAreaRow(
                          item: item,
                          api: api,
                          brand: brand,
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                item.tarifLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colors.onSurface,
                                ),
                              ),
                              Text(
                                item.jenisLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: brand.mutedText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!signedIn && available)
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.outlineVariant)),
                color: brand.panelFill.withValues(alpha: 0.35),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton(
                  onPressed: onLoginPrompt,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.surface,
                    side: BorderSide(color: colors.outlineVariant),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(item.loginLabel),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CatalogAreaRow extends StatefulWidget {
  const _CatalogAreaRow({
    required this.item,
    required this.api,
    required this.brand,
  });

  final CatalogItem item;
  final CatalogApi api;
  final PinjeminColors brand;

  @override
  State<_CatalogAreaRow> createState() => _CatalogAreaRowState();
}

class _CatalogAreaRowState extends State<_CatalogAreaRow> {
  Future<CatalogPickupMap?>? _pickupFuture;

  @override
  void initState() {
    super.initState();
    _initLookup();
  }

  @override
  void didUpdateWidget(covariant _CatalogAreaRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.api != widget.api ||
        oldWidget.item.areaPenjemputan != widget.item.areaPenjemputan) {
      _initLookup();
    }
  }

  void _initLookup() {
    if (widget.item.areaPenjemputan == null &&
        widget.api.supportsWebPickupFallback) {
      _pickupFuture = widget.api.pickupMap(widget.item.id);
    } else {
      _pickupFuture = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget buildRow(String text) => Row(
      children: [
        Icon(
          Icons.location_on_outlined,
          size: 15,
          color: widget.brand.mutedText,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: widget.brand.mutedText,
            ),
          ),
        ),
      ],
    );

    final future = _pickupFuture;
    if (future == null) {
      return buildRow(widget.item.areaLabel);
    }

    return FutureBuilder<CatalogPickupMap?>(
      future: future,
      builder: (context, snapshot) {
        final pickupMap = snapshot.data;
        if (pickupMap == null) {
          return buildRow(
            snapshot.connectionState == ConnectionState.done
                ? widget.item.areaLabel
                : 'Memuat area…',
          );
        }
        final publicArea = resolvePublicAreaFromPoint(pickupMap.point);
        return ValueListenableBuilder<LatLng?>(
          valueListenable: deviceLocationNotifier,
          builder: (context, userPos, _) {
            if (userPos == null) return buildRow(publicArea);
            final dist = formatRouteDistance(
              haversineMeters(userPos, pickupMap.point),
            );
            return buildRow('$publicArea · ~$dist');
          },
        );
      },
    );
  }
}

class _CatalogFilterDialog extends StatefulWidget {
  const _CatalogFilterDialog({required this.api, required this.initial});

  final CatalogApi api;
  final CatalogFilter initial;

  @override
  State<_CatalogFilterDialog> createState() => _CatalogFilterDialogState();
}

class _CatalogFilterDialogState extends State<_CatalogFilterDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _minPrice;
  late final TextEditingController _maxPrice;
  late Future<List<CatalogCategory>> _categories;
  int? _category;
  CatalogPriceType? _priceType;
  late CatalogSort _sort;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _minPrice = TextEditingController(text: initial.minPrice?.toString());
    _maxPrice = TextEditingController(text: initial.maxPrice?.toString());
    _category = initial.categoryId;
    _priceType = initial.priceType;
    _sort = initial.sort;
    _categories = widget.api.categories();
  }

  @override
  void dispose() {
    _minPrice.dispose();
    _maxPrice.dispose();
    super.dispose();
  }

  int? _readPrice(String? input) {
    final text = input?.trim() ?? '';
    return RegExp(r'^\d+$').hasMatch(text) ? int.tryParse(text) : null;
  }

  String? _validatePrice(String? input) {
    if (input == null || input.trim().isEmpty) return null;
    final value = _readPrice(input);
    if (value == null) return 'Masukkan angka bulat ≥ 0.';
    if (value > 2147483647) return 'Harga maksimal Rp 2.147.483.647.';
    return null;
  }

  void _apply() {
    if (_form.currentState?.validate() != true) return;
    Navigator.of(context).pop(
      CatalogFilter(
        query: widget.initial.query,
        categoryId: _category,
        priceType: _priceType,
        minPrice: _readPrice(_minPrice.text),
        maxPrice: _readPrice(_maxPrice.text),
        sort: _sort,
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Semantics(
    header: true,
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const inset = EdgeInsets.symmetric(horizontal: 16, vertical: 24);
      const padding = EdgeInsets.fromLTRB(20, 20, 20, 16);
      final contentWidth =
          (constraints.maxWidth - inset.horizontal - padding.horizontal)
              .clamp(0.0, 360.0)
              .toDouble();
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      return _buildDialog(
        context,
        inset,
        padding,
        contentWidth >= 300 * textScale,
      );
    },
  );

  Widget _buildDialog(
    BuildContext context,
    EdgeInsets inset,
    EdgeInsets padding,
    bool priceFieldsInRow,
  ) => AlertDialog(
    insetPadding: inset,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
    contentPadding: padding,
    actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Filter & urutan katalog'),
        const SizedBox(height: 4),
        Text(
          'Persempit hasil sesuai kebutuhanmu.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
    scrollable: true,
    content: Form(
      key: _form,
      child: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionTitle(context, 'Kategori barang'),
            const SizedBox(height: 10),
            FutureBuilder<List<CatalogCategory>>(
              future: _categories,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Text('Memuat kategori…');
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        error is CatalogFiltersUnavailable
                            ? error.message
                            : 'Kategori gagal dimuat.',
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _categories = widget.api.categories();
                        }),
                        child: const Text('Muat ulang kategori'),
                      ),
                    ],
                  );
                }
                final categories = snapshot.data ?? const [];
                return DropdownButtonFormField<int>(
                  key: const ValueKey('catalog-category'),
                  initialValue: _category ?? 0,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: [
                    const DropdownMenuItem(
                      value: 0,
                      child: Text('Semua kategori'),
                    ),
                    if (_category case final id?
                        when !categories.any((category) => category.id == id))
                      DropdownMenuItem(
                        value: id,
                        child: const Text('Kategori tidak tersedia'),
                      ),
                    for (final category in categories)
                      DropdownMenuItem(
                        value: category.id,
                        child: Text(
                          category.nama,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => _category = value == 0 ? null : value,
                );
              },
            ),
            const SizedBox(height: 20),
            _sectionTitle(context, 'Harga'),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const ValueKey('catalog-price-type'),
              initialValue: _priceType?.value ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Jenis harga'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Semua harga')),
                for (final type in CatalogPriceType.values)
                  DropdownMenuItem(value: type.value, child: Text(type.label)),
              ],
              onChanged: (value) => _priceType = CatalogPriceType.values
                  .where((type) => type.value == value)
                  .firstOrNull,
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final minPrice = TextFormField(
                  key: const ValueKey('catalog-min-price'),
                  controller: _minPrice,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  validator: _validatePrice,
                  decoration: const InputDecoration(
                    labelText: 'Minimum (Rp)',
                    errorMaxLines: 3,
                  ),
                );
                final maxPrice = TextFormField(
                  key: const ValueKey('catalog-max-price'),
                  controller: _maxPrice,
                  keyboardType: TextInputType.number,
                  validator: (input) {
                    final error = _validatePrice(input);
                    if (error != null) return error;
                    final min = _readPrice(_minPrice.text);
                    final max = _readPrice(input);
                    if (min != null && max != null && min > max) {
                      return 'Harga maksimum di bawah minimum.';
                    }
                    return null;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Maksimum (Rp)',
                    errorMaxLines: 3,
                  ),
                );
                if (priceFieldsInRow) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: minPrice),
                      const SizedBox(width: 12),
                      Expanded(child: maxPrice),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [minPrice, const SizedBox(height: 12), maxPrice],
                );
              },
            ),
            const SizedBox(height: 20),
            _sectionTitle(context, 'Urutan hasil'),
            const SizedBox(height: 10),
            DropdownButtonFormField<CatalogSort>(
              key: const ValueKey('catalog-sort'),
              initialValue: _sort,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Urutkan'),
              items: [
                for (final sort in CatalogSort.values)
                  DropdownMenuItem(value: sort, child: Text(sort.label)),
              ],
              onChanged: (sort) => _sort = sort ?? CatalogSort.terbaru,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Terapkan')),
    ],
  );
}
