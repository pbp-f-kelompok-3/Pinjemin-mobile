import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../services/onboarding_api.dart';
import '../services/private_request.dart';
import '../services/session_provider.dart';

const _placeSuggestions = ['Perpustakaan UI', 'Stasiun UI', 'Masjid UI'];

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({
    super.key,
    required this.profile,
    this.pickPhoto = pickPhotoFromDevice,
  });

  final Profile profile;
  final PhotoPicker pickPhoto;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _phone;
  late final TextEditingController _location;
  late final TextEditingController _bio;

  PickedPhoto? _photo;
  bool _removePhoto = false;
  bool? _showPhotoInPublicCatalog;
  bool _pickingPhoto = false;
  bool _saving = false;
  String? _photoError;
  String? _error;

  bool get _busy => _saving || _pickingPhoto;

  @override
  void initState() {
    super.initState();
    _phone = TextEditingController(text: widget.profile.phone);
    _location = TextEditingController(text: widget.profile.location);
    _bio = TextEditingController(text: widget.profile.bio);
    _showPhotoInPublicCatalog = widget.profile.showPhotoInPublicCatalog;
  }

  @override
  void dispose() {
    _phone.dispose();
    _location.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_busy) return;
    setState(() {
      _pickingPhoto = true;
      _photoError = null;
      _error = null;
    });
    try {
      final picked = await widget.pickPhoto();
      if (!mounted || picked == null) return;
      final validation = validateProfilePhoto(picked);
      if (validation != null) {
        setState(() => _photoError = validation);
        return;
      }
      setState(() {
        _photo = picked;
        _removePhoto = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = 'Foto belum dapat dipilih. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  void _clearPhoto() {
    if (_busy) return;
    setState(() {
      _photo = null;
      _removePhoto = true;
      _photoError = null;
    });
  }

  String? _validatePhone(String? value) {
    final raw = (value ?? '').replaceAll(RegExp(r'[\s\-]'), '');
    if (raw.isEmpty) return 'Nomor WhatsApp wajib diisi.';
    if (!RegExp(r'^\+?\d{9,15}$').hasMatch(raw)) {
      return 'Nomor WhatsApp tidak valid. Contoh: 08123456789.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final auth = AuthService(context.read<CookieRequest>());
    final session = context.read<SessionProvider>();
    try {
      final updated = await privateRequest(
        context,
        () => auth.updateProfile(
          phone: _phone.text.trim(),
          location: _location.text.trim(),
          bio: _bio.text.trim(),
          photoName: _photo?.name,
          photoBytes: _photo?.bytes,
          removePhoto: _removePhoto,
          showPhotoInPublicCatalog: _showPhotoInPublicCatalog,
        ),
      );
      if (!mounted) return;
      session.setProfile(updated);
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = theme.extension<PinjeminColors>() ?? PinjeminColors.light;
    final existingUrl = _removePhoto ? null : widget.profile.photoUrl;
    final hasAnyPhoto = _photo != null || existingUrl != null;

    ImageProvider<Object>? avatarImage;
    if (_photo != null) {
      avatarImage = MemoryImage(_photo!.bytes);
    } else if (existingUrl != null) {
      avatarImage = NetworkImage(existingUrl);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Edit profil')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          children: [
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 46,
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    foregroundImage: avatarImage,
                    onForegroundImageError: avatarImage != null
                        ? (_, _) {}
                        : null,
                    child: Text(
                      widget.profile.displayName[0].toUpperCase(),
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickPhoto,
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: Text(
                          _pickingPhoto
                              ? 'Memilih…'
                              : hasAnyPhoto
                              ? 'Ganti foto'
                              : 'Pilih foto',
                        ),
                      ),
                      if (hasAnyPhoto)
                        TextButton.icon(
                          onPressed: _busy ? null : _clearPhoto,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Hapus foto'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'JPG atau PNG, maks. 10 MB.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: brand.mutedText,
                    ),
                  ),
                  if (_photoError case final error?) ...[
                    const SizedBox(height: 6),
                    Text(
                      error,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_showPhotoInPublicCatalog case final enabled?) ...[
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampilkan foto profil di katalog publik'),
                subtitle: const Text(
                  'Jika diaktifkan, foto profil terlihat pada detail barang aktif '
                  'meski pengunjung belum masuk. Nama SSO dan ringkasan ulasan '
                  'tetap terlihat tanpa login meski foto disembunyikan.',
                ),
                value: enabled,
                onChanged: _busy
                    ? null
                    : (value) =>
                          setState(() => _showPhotoInPublicCatalog = value),
              ),
            ],
            const SizedBox(height: 24),
            TextFormField(
              controller: _phone,
              enabled: !_saving,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nomor WhatsApp',
                hintText: '08XXXXXXXXXX',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: _validatePhone,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _location,
              enabled: !_saving,
              maxLength: 100,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Titik temu favorit',
                hintText: 'mis. Perpustakaan UI, Stasiun UI, Kantin Fasilkom',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final place in _placeSuggestions)
                  ActionChip(
                    label: Text(place),
                    onPressed: _saving
                        ? null
                        : () => setState(() => _location.text = place),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _bio,
              enabled: !_saving,
              maxLength: 300,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Bio singkat',
                hintText: 'Ceritakan sedikit tentang dirimu atau barangmu…',
                alignLabelWithHint: true,
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(
                error,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.error,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Simpan perubahan'),
            ),
          ],
        ),
      ),
    );
  }
}
