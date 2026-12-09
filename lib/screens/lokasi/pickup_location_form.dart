import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../models/location.dart';
import '../../services/auth_service.dart';
import '../../services/device_location.dart';
import '../../services/location_api.dart';
import '../../services/private_request.dart';
import '../../services/public_area.dart';
import 'location_map.dart';

class _CampusPreset {
  const _CampusPreset(this.name, this.point);

  final String name;
  final LatLng point;
}

const _campusPresets = <_CampusPreset>[
  _CampusPreset('Kutek UI', LatLng(-6.3646, 106.8235)),
  _CampusPreset('Fasilkom UI', LatLng(-6.3645, 106.8286)),
  _CampusPreset('Stasiun UI', LatLng(-6.3607, 106.8318)),
  _CampusPreset('Pondok Cina', LatLng(-6.3690, 106.8323)),
  _CampusPreset('Kukusan', LatLng(-6.3688, 106.8206)),
];

class PickupLocationForm extends StatefulWidget {
  const PickupLocationForm({super.key, required this.api, this.location});

  final LocationApi api;
  final PickupLocation? location;

  @override
  State<PickupLocationForm> createState() => _PickupLocationFormState();
}

class _PickupLocationFormState extends State<PickupLocationForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _label;
  late final TextEditingController _address;
  LatLng? _point;
  LatLng? _cameraTarget;
  bool _locating = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.location?.label);
    _address = TextEditingController(text: widget.location?.address);
    _point = widget.location?.point;
  }

  @override
  void dispose() {
    _label.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    final point = _point;
    if (point == null) {
      setState(() => _error = 'Pilih titik penjemputan di peta.');
      return;
    }
    if (!valid) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await privateRequest(
        context,
        () => widget.api.save(
          id: widget.location?.id,
          label: _label.text.trim(),
          address: _address.text.trim(),
          point: point,
        ),
      );
      if (mounted) Navigator.pop(context, saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _saving = false;
      });
    }
  }

  Future<void> _useDeviceLocation() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final point = await currentDeviceLocation();
      if (!mounted) return;
      setState(() {
        _point = point;
        _cameraTarget = point;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Lokasi belum dapat dideteksi. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _selectPreset(_CampusPreset preset) {
    if (_saving || _locating) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _point = preset.point;
      _cameraTarget = preset.point;
      _error = null;
    });
  }

  Widget _buildFieldsCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Detail lokasi',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Nama lokasi & patokan hanya dibagikan ke peminjam setelah pesanan terkonfirmasi.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _label,
              enabled: !_saving,
              maxLength: 100,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Label lokasi',
                hintText: 'Contoh: Kos Kukusan, Gerbang Kutek',
              ),
              validator: (text) =>
                  text!.trim().isEmpty ? 'Isi label lokasi.' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _address,
              enabled: !_saving,
              maxLength: 255,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat penjemputan',
                hintText: 'Patokan atau alamat lengkap titik temu',
              ),
              validator: (text) =>
                  text!.trim().isEmpty ? 'Isi alamat penjemputan.' : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapCard(BuildContext context, {required double mapHeight}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = _point;
    final publicArea =
        selected != null ? resolvePublicAreaFromPoint(selected) : null;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Titik penjemputan di peta',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Ketuk peta untuk memilih titik penjemputan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final preset in _campusPresets)
                  ActionChip(
                    label: Text(preset.name),
                    avatar: const Icon(Icons.place_outlined, size: 16),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving || _locating
                        ? null
                        : () => _selectPreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            LocationMap(
              key: ValueKey(_cameraTarget),
              initialCenter:
                  _cameraTarget ?? widget.location?.point ?? campusCenter,
              point: selected,
              height: mapHeight,
              onPointSelected: (point) {
                if (_saving || _locating) return;
                FocusScope.of(context).unfocus();
                setState(() {
                  _point = point;
                  _error = null;
                });
              },
            ),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: selected == null
                  ? Text(
                      'Belum ada pin dipilih. Ketuk peta atau pakai lokasi saat ini.',
                      key: const ValueKey('no-point'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  : Container(
                      key: ValueKey(
                        '${selected.latitude.toStringAsFixed(4)},${selected.longitude.toStringAsFixed(4)}',
                      ),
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
                            Icons.verified_outlined,
                            size: 18,
                            color: colors.onSurface,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Area publik: $publicArea · '
                              '${selected.latitude.toStringAsFixed(4)}, '
                              '${selected.longitude.toStringAsFixed(4)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving || _locating ? null : _useDeviceLocation,
              icon: _locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              label: Text(
                _locating ? 'Mendeteksi lokasi…' : 'Gunakan lokasi saya',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmitBar(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error case final error?) ...[
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          onPressed: _saving || _locating ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded),
          label: Text(_saving ? 'Menyimpan…' : 'Simpan lokasi'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.location == null ? 'Tambah lokasi' : 'Edit lokasi'),
      ),
      body: Form(
        key: _form,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 840) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildFieldsCard(context),
                          const SizedBox(height: 16),
                          _buildSubmitBar(context),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 6,
                      child: _buildMapCard(context, mapHeight: 380),
                    ),
                  ],
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _buildFieldsCard(context),
                const SizedBox(height: 16),
                _buildMapCard(context, mapHeight: 260),
                const SizedBox(height: 16),
                _buildSubmitBar(context),
              ],
            );
          },
        ),
      ),
    );
  }
}
