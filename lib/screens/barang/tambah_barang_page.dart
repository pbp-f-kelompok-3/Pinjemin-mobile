import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../../models/barang.dart';
import '../../models/location.dart';
import '../../services/auth_service.dart';
import '../../services/barang_api.dart';
import '../../services/location_api.dart';
import '../lokasi/location_map.dart';
import '../lokasi/pickup_location_form.dart';
import 'barang_widgets.dart';

class TambahBarangPage extends StatefulWidget {
  const TambahBarangPage({
    super.key,
    this.barang,
    this.api,
    this.locationApi,
    this.pickPhoto,
  });

  final Barang? barang;
  final BarangApi? api;
  final LocationApi? locationApi;
  final Future<PlatformFile?> Function()? pickPhoto;

  @override
  State<TambahBarangPage> createState() => _TambahBarangPageState();
}

class _TambahBarangPageState extends State<TambahBarangPage> {
  static const _keepLocation = 0;
  static const _maxPhotoBytes = 5 * 1024 * 1024;
  static const _photoExtensions = ['jpg', 'jpeg', 'png', 'webp'];
  static const _sessionMessage =
      'Sesi Anda telah berakhir. Silakan masuk kembali sebelum menyimpan.';

  final _form = GlobalKey<FormState>();
  late final BarangApi _barangApi;
  late final LocationApi _locationApi;
  late final bool _ownsBarangApi;
  late final bool _ownsLocationApi;
  late final TextEditingController _nama;
  late final TextEditingController _deskripsi;
  late final TextEditingController _tarif;
  late String _jenis;
  late String _status;
  int? _kategori;
  int? _pickupLocation;
  ({PlatformFile file, Uint8List bytes})? _foto;

  List<BarangCategory>? _categories;
  List<PickupLocation>? _locations;
  bool _loadingCategories = false;
  bool _loadingLocations = false;
  String? _categoriesError;
  String? _locationsError;
  String? _photoError;
  String? _saveError;
  Map<String, String> _fieldErrors = {};
  bool _sessionExpired = false;
  bool _saving = false;
  bool _pickingPhoto = false;
  bool _openingLocation = false;
  bool _relogging = false;
  bool _hasDraft = false;
  bool _confirmingExit = false;

  bool get _editing => widget.barang != null;
  bool get _busy => _saving || _pickingPhoto || _openingLocation || _relogging;
  bool get _canSave =>
      !_busy &&
      !_sessionExpired &&
      !_loadingCategories &&
      _categoriesError == null &&
      _categories?.isNotEmpty == true &&
      (_pickupLocation == _keepLocation ||
          (!_loadingLocations &&
              _locationsError == null &&
              _locations?.isNotEmpty == true));

  @override
  void initState() {
    super.initState();
    _ownsBarangApi = widget.api == null;
    _ownsLocationApi = widget.locationApi == null;
    _barangApi = widget.api ?? BarangApi(context.read<CookieRequest>());
    _locationApi =
        widget.locationApi ?? LocationApi(context.read<CookieRequest>());
    final barang = widget.barang;
    _nama = TextEditingController(text: barang?.nama);
    _deskripsi = TextEditingController(text: barang?.deskripsi);
    _tarif = TextEditingController(
      text: barang != null && barang.tarifPerHari > 0
          ? '${barang.tarifPerHari}'
          : '',
    );
    _jenis = barang?.jenis ?? 'sewa';
    _status = barang?.status ?? 'aktif';
    _kategori = barang?.kategori;
    _pickupLocation = _editing ? _keepLocation : null;
    _loadCategories();
    _loadLocations();
  }

  @override
  void dispose() {
    _nama.dispose();
    _deskripsi.dispose();
    _tarif.dispose();
    if (_ownsBarangApi) _barangApi.close();
    if (_ownsLocationApi) _locationApi.close();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    if (_loadingCategories) return;
    setState(() {
      _loadingCategories = true;
      _categoriesError = null;
    });
    try {
      final categories = await _barangApi.categories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        if (!categories.any((category) => category.id == _kategori)) {
          _kategori = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (error is BarangApiException && error.sessionExpired) {
          _sessionExpired = true;
        } else {
          _categoriesError = error is ApiException
              ? error.message
              : 'Kategori belum dapat dimuat.';
        }
      });
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  Future<void> _loadLocations() async {
    if (_loadingLocations) return;
    setState(() {
      _loadingLocations = true;
      _locationsError = null;
    });
    try {
      final locations = await _locationApi.savedLocations();
      if (!mounted) return;
      setState(() {
        _locations = locations;
        if (_pickupLocation != _keepLocation &&
            !locations.any((location) => location.id == _pickupLocation)) {
          _pickupLocation = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _locationsError = error is ApiException
            ? error.message
            : 'Lokasi tersimpan belum dapat dimuat.';
      });
    } finally {
      if (mounted) setState(() => _loadingLocations = false);
    }
  }

  Future<void> _addLocation() async {
    if (_busy || _loadingLocations || _sessionExpired) return;
    setState(() => _openingLocation = true);
    try {
      final saved = await Navigator.of(context).push<PickupLocation>(
        MaterialPageRoute(
          builder: (_) => PickupLocationForm(api: _locationApi),
        ),
      );
      if (mounted && saved != null) {
        await _loadLocations();
        if (mounted) {
          _change('pickup_location', () {
            final current = _locations ?? const <PickupLocation>[];
            if (!current.any((location) => location.id == saved.id)) {
              _locations = [...current, saved];
            }
            _pickupLocation = saved.id;
          });
        }
      }
    } finally {
      if (mounted) setState(() => _openingLocation = false);
    }
  }

  String? _validatePhoto(PlatformFile file, Uint8List bytes) {
    if (bytes.isEmpty) return 'Foto tidak dapat dibaca.';
    if (bytes.length > _maxPhotoBytes) {
      return 'Ukuran foto maksimal 5 MB.';
    }

    bool hasSignature(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    final matchesFormat = switch (file.extension?.toLowerCase()) {
      'jpg' || 'jpeg' => hasSignature(const [0xff, 0xd8, 0xff]),
      'png' => hasSignature(const [0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]),
      'webp' =>
        hasSignature(const [0x52, 0x49, 0x46, 0x46]) &&
            hasSignature(const [0x57, 0x45, 0x42, 0x50], 8),
      _ => false,
    };
    return matchesFormat
        ? null
        : 'Gunakan foto JPG, PNG, atau WebP yang valid.';
  }

  Future<void> _pickPhoto() async {
    if (_busy) return;
    setState(() => _pickingPhoto = true);
    try {
      final file =
          await (widget.pickPhoto?.call() ??
              FilePicker.pickFile(
                type: FileType.custom,
                allowedExtensions: _photoExtensions,
              ));
      if (!mounted || file == null) return;
      final size = file.lengthSync() ?? await file.length();
      if (!mounted) return;
      if (size != null && size > _maxPhotoBytes) {
        setState(() => _photoError = 'Ukuran foto maksimal 5 MB.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final error = _validatePhoto(file, bytes);
      if (error != null) {
        setState(() => _photoError = error);
        return;
      }
      _change('foto_utama', () {
        _foto = (file: file, bytes: bytes);
        _photoError = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = 'Foto belum dapat dibuka. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  void _change(String field, [VoidCallback? update]) {
    setState(() {
      update?.call();
      _hasDraft = true;
      _fieldErrors.remove(field);
    });
  }

  void _applySaveError(BarangApiException error) {
    final fieldErrors = <String, String>{};
    final otherErrors = <String>{};
    for (final entry in error.errors.entries) {
      final field = switch (entry.key) {
        'nama_barang' ||
        'deskripsi' ||
        'kategori' ||
        'jenis_penawaran' ||
        'foto_utama' => entry.key,
        'pickup_location' ||
        'lokasi' ||
        'pickup_latitude' ||
        'pickup_longitude' ||
        'pickup_mode' => 'pickup_location',
        'tarif_per_hari' when _jenis == 'sewa' => entry.key,
        'status_penawaran' when _editing => entry.key,
        _ => null,
      };
      if (field != null) {
        fieldErrors.update(
          field,
          (value) => '$value\n${entry.value}',
          ifAbsent: () => entry.value,
        );
      } else if (entry.value != error.message) {
        otherErrors.add(entry.value);
      }
    }
    setState(() {
      _sessionExpired = error.sessionExpired;
      _fieldErrors = fieldErrors;
      _saveError = error.sessionExpired
          ? null
          : [error.message, ...otherErrors].join('\n');
    });
  }

  Future<void> _save() async {
    if (!_canSave || _confirmingExit) return;
    FocusScope.of(context).unfocus();
    final valid = _form.currentState!.validate();
    final photo = _foto?.file;
    final needsPhoto = !_editing && photo == null;
    if (needsPhoto) {
      setState(() => _photoError ??= 'Pilih foto utama barang.');
    }
    if (!valid || needsPhoto) return;

    setState(() {
      _saving = true;
      _saveError = null;
      _fieldErrors.clear();
      _photoError = null;
    });
    try {
      final saved = await _barangApi.save(
        id: widget.barang?.id,
        nama: _nama.text.trim(),
        deskripsi: _deskripsi.text.trim(),
        kategori: _kategori!,
        jenis: _jenis,
        tarifPerHari: _jenis == 'sewa'
            ? int.parse(_tarif.text.trim(), radix: 10)
            : 0,
        status: _editing ? _status : null,
        pickupLocation: _pickupLocation == _keepLocation
            ? null
            : _pickupLocation,
        foto: photo,
      );
      if (mounted) Navigator.of(context).pop<Barang>(saved);
    } on BarangApiException catch (error) {
      if (mounted) _applySaveError(error);
    } on ApiException catch (error) {
      if (mounted) setState(() => _saveError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _saveError = 'Barang belum dapat disimpan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancel() async {
    if (_busy || _confirmingExit || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (_hasDraft) {
      _confirmingExit = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Buang perubahan?'),
          content: const Text('Data barang yang belum disimpan akan hilang.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Lanjut mengisi'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Buang perubahan'),
            ),
          ],
        ),
      );
      _confirmingExit = false;
      if (!mounted || discard != true) return;
    }
    Navigator.of(context).pop<Barang>();
  }

  Future<void> _logInAgain() async {
    if (_busy) return;
    setState(() {
      _relogging = true;
      _saveError = null;
    });
    try {
      await loginUlangBarang(context);
    } catch (_) {
      if (mounted) {
        setState(() => _saveError = 'Gagal membuka halaman masuk. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _relogging = false);
    }
  }

  InputDecoration _decoration(String label, String field) => InputDecoration(
    labelText: label,
    errorText: _fieldErrors[field],
    errorMaxLines: 3,
  );

  Widget _errorText(String message) => Text(
    message,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );

  Widget _retry(String message, VoidCallback retry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _errorText(message),
      TextButton(
        onPressed: _busy ? null : retry,
        child: const Text('Coba lagi'),
      ),
    ],
  );

  Widget _categoryField() {
    final categories = _categories;
    if (_loadingCategories) return const LinearProgressIndicator();
    if (_categoriesError case final error?) {
      return _retry(error, _loadCategories);
    }
    if (categories == null) return const SizedBox.shrink();
    if (categories.isEmpty) {
      return _retry('Belum ada kategori barang.', _loadCategories);
    }
    return DropdownButtonFormField<int>(
      initialValue: _kategori,
      isExpanded: true,
      decoration: _decoration('Kategori', 'kategori'),
      items: [
        for (final category in categories)
          DropdownMenuItem(
            value: category.id,
            child: Text(category.nama, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _busy
          ? null
          : (id) => _change('kategori', () => _kategori = id),
      validator: (id) => id == null ? 'Pilih kategori barang.' : null,
    );
  }

  PickupLocation? _selectedLocation(List<PickupLocation> locations) {
    final targetId = _pickupLocation == _keepLocation
        ? widget.barang?.lokasi
        : _pickupLocation;
    if (targetId == null) return null;
    for (final location in locations) {
      if (location.id == targetId) return location;
    }
    return null;
  }

  Widget _locationPreviewCard(PickupLocation location) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LocationMap(
            key: ValueKey(location.point),
            initialCenter: location.point,
            initialZoom: 16,
            point: location.point,
            height: 170,
            borderRadius: BorderRadius.zero,
            preview: true,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  child: const Icon(Icons.location_on, size: 16),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        location.label,
                        style: theme.textTheme.titleSmall,
                      ),
                      if (location.address.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          location.address,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationFields() {
    final barang = widget.barang;
    final locations = _locations ?? const <PickupLocation>[];
    final selectedLocation = _selectedLocation(locations);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (barang != null) ...[
          Text('Lokasi saat ini: ${barang.lokasiLabel}'),
          const SizedBox(height: 8),
        ],
        if (barang != null || locations.isNotEmpty)
          DropdownButtonFormField<int>(
            key: ValueKey(_pickupLocation),
            initialValue: _pickupLocation,
            isExpanded: true,
            decoration: _decoration('Lokasi penjemputan', 'pickup_location'),
            items: [
              if (barang != null)
                const DropdownMenuItem(
                  value: _keepLocation,
                  child: Text(
                    'Pertahankan lokasi saat ini',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              for (final location in locations)
                DropdownMenuItem(
                  value: location.id,
                  child: Text(location.label, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _busy || _loadingLocations
                ? null
                : (id) =>
                      _change('pickup_location', () => _pickupLocation = id),
            validator: (id) => id == null ? 'Pilih lokasi penjemputan.' : null,
          ),
        if (selectedLocation != null) _locationPreviewCard(selectedLocation),
        if (_loadingLocations) const LinearProgressIndicator(),
        if (_locationsError case final error?) _retry(error, _loadLocations),
        if (!_loadingLocations && _locationsError == null && locations.isEmpty)
          const Text(
            'Belum ada lokasi tersimpan. Tambahkan lokasi baru untuk dipilih.',
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy || _loadingLocations || _sessionExpired
              ? null
              : _addLocation,
          icon: const Icon(Icons.add_location_alt_outlined),
          label: const Text('Tambah lokasi baru'),
        ),
      ],
    );
  }

  Widget _photoFields() {
    final bytes = _foto?.bytes;
    final existing = widget.barang?.foto;
    final error = _photoError ?? _fieldErrors['foto_utama'];
    final theme = Theme.of(context);
    Widget previewError(
      BuildContext context,
      Object error,
      StackTrace? trace,
    ) => const Center(child: Text('Pratinjau foto tidak tersedia.'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Foto utama', style: theme.textTheme.titleMedium),
        Text(
          _editing
              ? 'Opsional saat mengedit. JPG, PNG, atau WebP, maks. 5 MB.'
              : 'Wajib. JPG, PNG, atau WebP, maks. 5 MB.',
          style: theme.textTheme.bodySmall,
        ),
        if (bytes != null || existing != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 180,
              width: double.infinity,
              child: bytes != null
                  ? Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      cacheWidth: 900,
                      errorBuilder: previewError,
                    )
                  : Image.network(
                      existing.toString(),
                      fit: BoxFit.contain,
                      errorBuilder: previewError,
                    ),
            ),
          ),
        ],
        if (_foto case final photo?)
          Text(photo.file.name, style: theme.textTheme.bodySmall),
        if (error != null) _errorText(error),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickPhoto,
              icon: const Icon(Icons.image_outlined),
              label: Text(
                bytes == null && existing == null ? 'Pilih foto' : 'Ganti foto',
              ),
            ),
            if (_foto != null)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _change('foto_utama', () {
                        _foto = null;
                        _photoError = null;
                      }),
                child: Text(_editing ? 'Gunakan foto lama' : 'Hapus pilihan'),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<Barang>(
    canPop: !_busy && !_hasDraft,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _cancel();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit Barang' : 'Tambah Barang')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nama,
                      enabled: !_busy,
                      maxLength: 200,
                      textInputAction: TextInputAction.next,
                      decoration: _decoration('Nama barang', 'nama_barang'),
                      onChanged: (_) => _change('nama_barang'),
                      validator: (value) =>
                          value!.trim().isEmpty ? 'Isi nama barang.' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _deskripsi,
                      enabled: !_busy,
                      maxLength: 1000,
                      minLines: 3,
                      maxLines: 6,
                      decoration: _decoration('Deskripsi', 'deskripsi'),
                      onChanged: (_) => _change('deskripsi'),
                      validator: (value) => value!.trim().isEmpty
                          ? 'Isi deskripsi barang.'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    _categoryField(),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _jenis,
                      decoration: _decoration(
                        'Jenis penawaran',
                        'jenis_penawaran',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'gratis',
                          child: Text('Pinjam gratis'),
                        ),
                        DropdownMenuItem(
                          value: 'sewa',
                          child: Text('Sewa harian'),
                        ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => _change('jenis_penawaran', () {
                              _jenis = value!;
                              _fieldErrors.remove('tarif_per_hari');
                            }),
                    ),
                    if (_jenis == 'sewa') ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _tarif,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        decoration: _decoration(
                          'Tarif sewa per hari (Rp)',
                          'tarif_per_hari',
                        ),
                        onChanged: (_) => _change('tarif_per_hari'),
                        validator: (value) {
                          final tariff = int.tryParse(value!.trim(), radix: 10);
                          return tariff == null ||
                                  tariff < 1 ||
                                  tariff > 2147483647
                              ? 'Masukkan tarif antara Rp 1 dan Rp 2.147.483.647.'
                              : null;
                        },
                      ),
                    ],
                    if (_editing) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _status,
                        decoration: _decoration(
                          'Status penawaran',
                          'status_penawaran',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'aktif',
                            child: Text('Aktif'),
                          ),
                          DropdownMenuItem(
                            value: 'nonaktif',
                            child: Text('Nonaktif'),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) => _change(
                                'status_penawaran',
                                () => _status = value!,
                              ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    _locationFields(),
                    const SizedBox(height: 20),
                    _photoFields(),
                    const SizedBox(height: 20),
                    if (_sessionExpired) ...[
                      _errorText(_sessionMessage),
                      TextButton(
                        onPressed: _busy ? null : _logInAgain,
                        child: const Text('Masuk lagi'),
                      ),
                    ],
                    if (_saveError case final error?) _errorText(error),
                    if (_saving) const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: _canSave ? _save : null,
                      child: Text(_saving ? 'Menyimpan…' : 'Simpan barang'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _cancel,
                      child: const Text('Batal'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
