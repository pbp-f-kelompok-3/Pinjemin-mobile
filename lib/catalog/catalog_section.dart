import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Katalog barang',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            IconButton(
              tooltip: 'Muat ulang katalog',
              onPressed: _loading ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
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
            errorText: _searchError,
            suffixIcon: IconButton(
              tooltip: 'Cari di katalog',
              onPressed: _submitSearch,
              icon: const Icon(Icons.search),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _openFilters,
              icon: const Icon(Icons.tune),
              label: const Text('Filter & urutan'),
            ),
            if (_filter.isActive)
              TextButton(
                onPressed: () => _applyFilter(const CatalogFilter()),
                child: const Text('Reset filter'),
              ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          Text(_error!),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _load(_retryPage, fromEnd: _retryFromEnd),
              child: const Text('Coba lagi'),
            ),
          ),
        ],
        if (page != null) ...[
          if (count == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _filter.isActive
                    ? 'Tidak ada barang yang cocok dengan filter.'
                    : 'Belum ada barang di katalog.',
              ),
            ),
          for (final item in page.results.skip(_offset).take(_batchSize))
            Card(
              key: ValueKey(item.id),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () => _openDetail(item),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          CatalogPhoto(api: _api, uri: item.foto, large: false),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.nama,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${item.kategoriNama} · ${item.jenisLabel} · ${item.ketersediaan.label}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (item.ringkasan.isNotEmpty)
                                  Text(
                                    item.ringkasan,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_outlined,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(child: Text(item.areaLabel)),
                                  ],
                                ),
                                Text(
                                  item.tarifLabel,
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!signedIn &&
                      item.ketersediaan == CatalogAvailability.tersedia)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: OutlinedButton(
                          onPressed: () => _openDetail(item, promptLogin: true),
                          child: Text(item.loginLabel),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (hasBack || hasNext)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (hasBack)
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () {
                            if (_offset > 0) {
                              setState(() => _offset -= _batchSize);
                            } else {
                              _load(back!, fromEnd: true);
                            }
                          },
                    child: const Text('Sebelumnya'),
                  ),
                if (hasNext)
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () {
                            if (localNext) {
                              setState(() => _offset += _batchSize);
                            } else {
                              _load(next!);
                            }
                          },
                    child: const Text('Selanjutnya'),
                  ),
              ],
            ),
        ],
      ],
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

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Filter & urutan katalog'),
    scrollable: true,
    content: Form(
      key: _form,
      child: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            TextFormField(
              key: const ValueKey('catalog-min-price'),
              controller: _minPrice,
              keyboardType: TextInputType.number,
              validator: _validatePrice,
              decoration: const InputDecoration(
                labelText: 'Harga minimum (Rp)',
              ),
            ),
            TextFormField(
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
                labelText: 'Harga maksimum (Rp)',
              ),
            ),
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
