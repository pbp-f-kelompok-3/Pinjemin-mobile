import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../services/onboarding_api.dart';
import '../services/session_provider.dart';
import '../widgets/privacy_policy.dart';

/// Opens the device's file picker for a photo. Resolves with null when the
/// user cancels.
typedef PhotoPicker = Future<PickedPhoto?> Function();

Future<PickedPhoto?> _pickFromDevice() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png'],
  );
  if (file == null) return null;
  return PickedPhoto(name: file.name, bytes: await file.readAsBytes());
}

/// Meeting points offered as one-tap suggestions in step 2.
const placeSuggestions = ['Perpustakaan UI', 'Stasiun UI', 'Masjid UI'];

const _consentMessage =
    'Kamu harus menyetujui Kebijakan Privasi dan Ketentuan Pinjemin.';

/// Same angle as the slash in the Pinjemin logo.
const _slashAngle = -22 * math.pi / 180;

/// First-login onboarding in three steps: welcome, profile, then mode and
/// privacy consent. AuthGate shows it while the session's profile is not
/// onboarded; saving replaces that profile, which opens Beranda.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.api,
    this.pickPhoto = _pickFromDevice,
  });

  /// Injected in tests; by default built from the app's [CookieRequest].
  final OnboardingApi? api;
  final PhotoPicker pickPhoto;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final OnboardingApi _api;
  late final TapGestureRecognizer _policyLink;
  final _phone = TextEditingController();
  final _location = TextEditingController();
  final _bio = TextEditingController();
  final _phoneFocus = FocusNode();

  int _step = 1;
  bool _forward = true;
  PickedPhoto? _photo;
  String _mode = 'renter';
  bool _accepted = false;
  bool _pickingPhoto = false;
  bool _saving = false;
  bool _leaving = false;

  String? _photoError;
  String? _phoneError;
  String? _locationError;
  String? _bioError;
  String? _modeError;
  String? _consentError;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? OnboardingApi(context.read<CookieRequest>());
    _policyLink = TapGestureRecognizer()..onTap = _showPolicy;
    // Keep anything the account already has, for example from the web
    final profile = context.read<SessionProvider>().profile;
    if (profile != null) {
      _phone.text = profile.phone;
      _location.text = profile.location;
      _bio.text = profile.bio;
      if (profile.mode == 'seller') _mode = 'seller';
    }
    _location.addListener(_onLocationChanged);
  }

  @override
  void dispose() {
    _policyLink.dispose();
    _phone.dispose();
    _location.dispose();
    _bio.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = step > _step;
      _step = step;
    });
  }

  void _back() {
    if (_saving || _leaving) return;
    if (_step > 1) {
      _goTo(_step - 1);
    } else {
      _confirmLeave();
    }
  }

  static String? _validatePhone(String value) {
    final raw = value.replaceAll(RegExp(r'[\s-]'), '');
    if (raw.isEmpty) return 'Nomor WhatsApp wajib diisi.';
    if (!RegExp(r'^\+?\d{9,15}$').hasMatch(raw)) {
      return 'Nomor WhatsApp tidak valid. Contoh: 08123456789.';
    }
    return null;
  }

  void _continueFromProfile() {
    final error = _validatePhone(_phone.text);
    if (error != null) {
      setState(() => _phoneError = error);
      _phoneFocus.requestFocus();
      return;
    }
    _goTo(3);
  }

  List<String> get _places => _location.text
      .split(',')
      .map((place) => place.trim())
      .where((place) => place.isNotEmpty)
      .toList();

  int _placeIndex(List<String> places, String place) => places.indexWhere(
    (existing) => existing.toLowerCase() == place.toLowerCase(),
  );

  void _togglePlace(String place) {
    final places = _places;
    final index = _placeIndex(places, place);
    if (index >= 0) {
      places.removeAt(index);
    } else {
      places.add(place);
    }
    final text = places.join(', ');
    _location.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Also redraws the suggestion chips, which follow the typed text.
  void _onLocationChanged() => setState(() => _locationError = null);

  Future<void> _pickPhoto() async {
    if (_pickingPhoto || _saving) return;
    setState(() => _pickingPhoto = true);
    try {
      final photo = await widget.pickPhoto();
      if (!mounted || photo == null) return;
      final error = validateProfilePhoto(photo);
      setState(() {
        _photoError = error;
        if (error == null) _photo = photo;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = 'Foto belum dapat dibuka. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_accepted) {
      setState(() => _consentError = _consentMessage);
      return;
    }
    final session = context.read<SessionProvider>();
    final revision = session.revision;
    final messenger = ScaffoldMessenger.of(context);
    final auth = AuthService(context.read<CookieRequest>());
    setState(() {
      _saving = true;
      _modeError = null;
      _consentError = null;
    });

    try {
      final profile = await _api.submit(
        phone: _phone.text.trim(),
        location: _location.text.trim(),
        bio: _bio.text.trim(),
        mode: _mode,
        photo: _photo,
      );
      // The user may have signed out while the request was running
      if (session.revision != revision) return;
      session.setProfile(profile);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Profil tersimpan. Selamat datang di Pinjemin.'),
        ),
      );
    } on OnboardingException catch (error) {
      if (mounted) _showServerErrors(error, messenger);
    } on ApiException catch (error) {
      if (error.sessionExpired && session.revision == revision) {
        session.clear();
        await auth.clearLocalSession();
      }
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showServerErrors(
    OnboardingException error,
    ScaffoldMessengerState messenger,
  ) {
    final errors = error.fieldErrors;
    setState(() {
      _photoError = errors['photo'];
      _phoneError = errors['phone'];
      _locationError = errors['location'];
      _bioError = errors['bio'];
      _modeError = errors['mode'];
      _consentError = errors['accept_privacy'];
    });
    const profileFields = ['photo', 'phone', 'location', 'bio'];
    if (profileFields.any(errors.containsKey)) _goTo(2);
    const shownFields = [...profileFields, 'mode', 'accept_privacy'];
    if (!shownFields.any(errors.containsKey)) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Profil kamu belum tersimpan. Kamu bisa melengkapinya lagi setelah masuk.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;

    final session = context.read<SessionProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final auth = AuthService(context.read<CookieRequest>());
    setState(() => _leaving = true);
    try {
      await auth.logout();
      session.clear();
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  void _showPolicy() {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: theme.colorScheme.surface,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Kebijakan privasi',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
              const Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: PrivacyPolicy(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = context.watch<SessionProvider>().profile;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final page = switch (_step) {
      1 => _WelcomeStep(
        firstName: profile?.firstName ?? '',
        busy: _leaving,
        onNext: () => _goTo(2),
      ),
      2 => _profileStep(profile),
      _ => _modeStep(),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: _step == 1
              ? theme.colorScheme.primary
              : theme.colorScheme.surface,
          body: AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOut,
            // Only the new step is drawn; the old one leaves at once
            layoutBuilder: (current, previous) =>
                current ?? const SizedBox.shrink(),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(_forward ? 0.08 : -0.08, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(key: ValueKey(_step), child: page),
          ),
        ),
      ),
    );
  }

  Widget _profileStep(Profile? profile) {
    final theme = Theme.of(context);
    final name = profile?.displayName ?? '';
    final npm = profile?.npm ?? '';

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Band(
                          step: 2,
                          title: 'Lengkapi profil kamu',
                          subtitle: 'Biar peminjam dan pemilik barang tahu cara menghubungi kamu.',
                          bottomPadding: 78,
                        ),
                        // Room for the lower part of the photo
                        SizedBox(height: 30),
                      ],
                    ),
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 52,
                      child: _SheetTop(),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Center(
                        child: _PhotoButton(
                          photo: _photo,
                          initial: name.isEmpty ? '?' : name[0].toUpperCase(),
                          busy: _pickingPhoto,
                          onTap: _pickPhoto,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium!.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _Hint(
                        npm.isEmpty
                            ? 'Dari SSO UI, tidak bisa diubah'
                            : '$npm, dari SSO UI, tidak bisa diubah',
                        icon: Icons.lock_outline,
                        center: true,
                      ),
                      const SizedBox(height: 4),
                      const _Hint(
                        'Foto opsional. JPG atau PNG, maks. 10 MB.',
                        center: true,
                      ),
                      if (_photoError != null)
                        _ErrorText(_photoError!, center: true),
                      const SizedBox(height: 20),
                      _Field(
                        label: 'No. WhatsApp',
                        required: true,
                        child: TextField(
                          controller: _phone,
                          focusNode: _phoneFocus,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(20),
                          ],
                          onChanged: (_) {
                            if (_phoneError != null) {
                              setState(() => _phoneError = null);
                            }
                          },
                          decoration: InputDecoration(
                            prefixIcon: const Icon(
                              Icons.phone_outlined,
                              size: 20,
                            ),
                            hintText: '08123456789',
                            helper: const _Hint(
                              'Hanya terlihat oleh rekan transaksi setelah pesanan diajukan.',
                              icon: Icons.lock_outline,
                            ),
                            errorText: _phoneError,
                            errorMaxLines: 2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      _Field(
                        label: 'Titik temu favorit',
                        child: TextField(
                          controller: _location,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(100),
                          ],
                          decoration: InputDecoration(
                            prefixIcon: const Icon(
                              Icons.place_outlined,
                              size: 20,
                            ),
                            hintText: 'Ketik atau pilih di bawah',
                            errorText: _locationError,
                            errorMaxLines: 2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Semantics(
                        label: 'Saran titik temu',
                        container: true,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final place in placeSuggestions)
                              _PlaceChip(
                                label: place,
                                selected: _placeIndex(_places, place) >= 0,
                                onTap: () => _togglePlace(place),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const _Hint(
                        'Bisa lebih dari satu, pisahkan dengan koma.',
                      ),
                      const SizedBox(height: 20),
                      _Field(
                        label: 'Bio singkat',
                        child: Stack(
                          children: [
                            TextField(
                              controller: _bio,
                              maxLength: 300,
                              minLines: 4,
                              maxLines: 4,
                              keyboardType: TextInputType.multiline,
                              textCapitalization: TextCapitalization.sentences,
                              onChanged: (_) {
                                if (_bioError != null) {
                                  setState(() => _bioError = null);
                                }
                              },
                              decoration: InputDecoration(
                                hintText: 'Ceritakan sedikit tentang kamu',
                                contentPadding: const EdgeInsets.fromLTRB(
                                  48,
                                  14,
                                  16,
                                  14,
                                ),
                                errorText: _bioError,
                                errorMaxLines: 2,
                              ),
                            ),
                            // Top-aligned like the other field icons, which
                            // a multi-line prefixIcon would not be
                            Positioned(
                              left: 14,
                              top: 16,
                              child: IgnorePointer(
                                child: Icon(
                                  Icons.notes_outlined,
                                  size: 20,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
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
        _BottomBar(
          back: OutlinedButton(
            onPressed: () => _goTo(1),
            child: const _ButtonLabel('Kembali'),
          ),
          next: ElevatedButton(
            onPressed: _continueFromProfile,
            child: const _ButtonLabel('Lanjut'),
          ),
        ),
      ],
    );
  }

  Widget _modeStep() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Stack(
                  children: [
                    _Band(
                      step: 3,
                      title: 'Mau mulai sebagai apa?',
                      subtitle: 'Bisa diganti kapan saja.',
                      bottomPadding: 44,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 22,
                      child: _SheetTop(),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ModeCard(
                        selected: _mode == 'renter',
                        icon: Icons.move_to_inbox_outlined,
                        title: 'Minjem',
                        description: 'Pinjam atau sewa barang dari sesama mahasiswa UI, mulai dari buku modul, kamera, sampai jas sidang.',
                        onTap: () => setState(() {
                          _mode = 'renter';
                          _modeError = null;
                        }),
                      ),
                      const SizedBox(height: 12),
                      _ModeCard(
                        selected: _mode == 'seller',
                        icon: Icons.outbox_outlined,
                        title: 'Minjemin',
                        description: 'Pinjamkan atau sewakan barang yang jarang kamu pakai. Hemat ruang dan dapat uang saku tambahan.',
                        onTap: () => setState(() {
                          _mode = 'seller';
                          _modeError = null;
                        }),
                      ),
                      if (_modeError != null) _ErrorText(_modeError!),
                      const SizedBox(height: 18),
                      _ConsentPanel(
                        accepted: _accepted,
                        policyLink: _policyLink,
                        onOpenPolicy: _showPolicy,
                        onChanged: (accepted) => setState(() {
                          _accepted = accepted;
                          if (accepted) _consentError = null;
                        }),
                      ),
                      if (_consentError != null) _ErrorText(_consentError!),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _BottomBar(
          nextFlex: 17,
          backFlex: 10,
          back: OutlinedButton(
            onPressed: _saving ? null : () => _goTo(2),
            child: const _ButtonLabel('Kembali'),
          ),
          next: ElevatedButton(
            onPressed: _saving ? null : _submit,
            child: _ButtonLabel(
              _saving ? 'Menyimpan…' : 'Mulai pakai Pinjemin',
            ),
          ),
        ),
      ],
    );
  }
}

class _WelcomeStep extends StatelessWidget {
  const _WelcomeStep({
    required this.firstName,
    required this.busy,
    required this.onNext,
  });

  final String firstName;
  final bool busy;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onPrimary;
    final text = theme.textTheme;

    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, viewport) => SingleChildScrollView(
                padding: const EdgeInsets.only(top: 20, bottom: 8),
                child: ConstrainedBox(
                  // On tall phones the pattern fills the room the text leaves
                  constraints: BoxConstraints(
                    minHeight: math.max(0, viewport.maxHeight - 28),
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 20),
                          child: _StepTop(step: 1),
                        ),
                        const SizedBox(height: 18),
                        const Expanded(child: _ItemPattern()),
                        const SizedBox(height: 18),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  firstName.isEmpty
                                      ? 'Halo.'
                                      : 'Halo, $firstName.',
                                  style: text.headlineLarge!.copyWith(
                                    fontSize: 40,
                                    height: 1.05,
                                    letterSpacing: -1.2,
                                    color: ink,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Selamat datang di Pinjemin.',
                                style: text.titleLarge!.copyWith(
                                  fontSize: 19,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 14),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.check_circle_outline,
                                        size: 18,
                                        color: ink,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Terverifikasi lewat SSO UI',
                                        style: text.labelLarge!.copyWith(
                                          fontSize: 13,
                                          color: ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Tempat sesama mahasiswa UI saling meminjamkan barang, '
                                'gratis atau sewa dengan harga terjangkau. Barang yang '
                                'jarang dipakai jadi berguna, dan kamu tidak perlu beli '
                                'baru.',
                                style: text.bodyLarge!.copyWith(
                                  fontSize: 15,
                                  height: 1.6,
                                  color: ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
            child: SizedBox(
              width: double.infinity,
              // Ink, not yellow: a yellow button would vanish on this page
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: ink,
                  foregroundColor: theme.colorScheme.surface,
                ),
                onPressed: busy ? null : onNext,
                child: const _ButtonLabel('Lanjut'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Logo and step progress at the top of every step.
class _StepTop extends StatelessWidget {
  const _StepTop({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // White behind the logo keeps its yellow slash visible here
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Image.asset(
              'assets/images/logo.png',
              height: 20,
              semanticLabel: 'Pinjemin',
            ),
          ),
        ),
        _StepProgress(step: step),
      ],
    );
  }
}

/// Three slashes like the one in the logo; done and current ones are filled.
class _StepProgress extends StatelessWidget {
  const _StepProgress({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onPrimary;

    return Semantics(
      label: 'Langkah $step dari 3',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 3; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.skewX(_slashAngle),
                child: Container(
                  width: 7,
                  height: i == step ? 28 : 20,
                  decoration: BoxDecoration(
                    color: i <= step ? ink : Colors.transparent,
                    border: Border.all(color: ink, width: 1.5),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 6),
          Text(
            '$step dari 3',
            style: theme.textTheme.labelLarge!.copyWith(
              fontSize: 13,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Things students often lend each other, tilted along the logo's slash. At
/// least 140 tall, and tiled across whatever room it gets, so tablets and
/// landscape phones are covered too.
class _ItemPattern extends StatelessWidget {
  const _ItemPattern();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 140,
        child: CustomPaint(
          painter: _ItemPatternPainter(
            color: Theme.of(context).colorScheme.onPrimary,
            textDirection: Directionality.of(context),
          ),
        ),
      ),
    );
  }
}

class _ItemPatternPainter extends CustomPainter {
  _ItemPatternPainter({required this.color, required this.textDirection});

  static const _icons = [
    Icons.menu_book_outlined,
    Icons.photo_camera_outlined,
    Icons.checkroom_outlined,
    Icons.calculate_outlined,
    Icons.umbrella_outlined,
    Icons.laptop_outlined,
    Icons.headphones_outlined,
    Icons.sports_basketball_outlined,
  ];
  static const _iconSize = 34.0;

  /// Distance between icons along a row, and between rows.
  static const _across = 80.0;
  static const _down = 60.0;

  final Color color;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final glyphs = [
      for (final icon in _icons)
        TextPainter(
          textDirection: textDirection,
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              fontSize: _iconSize,
              height: 1,
              leadingDistribution: TextLeadingDistribution.even,
              color: color,
            ),
          ),
        )..layout(),
    ];
    // Rotating about the centre, a grid that reaches half the diagonal in
    // every direction covers the whole box
    final reach =
        math.sqrt(size.width * size.width + size.height * size.height) / 2;
    final rows = (reach / _down).ceil() + 1;
    final columns = (reach / _across).ceil() + 1;

    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(size.width / 2, size.height / 2)
      ..rotate(_slashAngle);
    for (var row = -rows; row <= rows; row++) {
      final shift = row.isOdd ? _across / 2 : 0;
      for (var column = -columns; column <= columns; column++) {
        glyphs[(row * 3 + column) % glyphs.length].paint(
          canvas,
          Offset(
            column * _across + shift - _iconSize / 2,
            row * _down - _iconSize / 2,
          ),
        );
      }
    }
    canvas.restore();
    for (final glyph in glyphs) {
      glyph.dispose();
    }
  }

  @override
  bool shouldRepaint(_ItemPatternPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.textDirection != textDirection;
}

/// Yellow header of steps 2 and 3, drawn behind the status bar.
class _Band extends StatelessWidget {
  const _Band({
    required this.step,
    required this.title,
    required this.subtitle,
    required this.bottomPadding,
  });

  final int step;
  final String title;
  final String subtitle;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onPrimary;

    return ColoredBox(
      color: theme.colorScheme.primary,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 20,
          20,
          bottomPadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StepTop(step: step),
            const SizedBox(height: 18),
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.headlineMedium!.copyWith(
                  fontSize: 26,
                  height: 1.15,
                  letterSpacing: -0.78,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 14.5,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded top edge of the white sheet, laid over the bottom of the band.
class _SheetTop extends StatelessWidget {
  const _SheetTop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
    );
  }
}

class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    required this.photo,
    required this.initial,
    required this.busy,
    required this.onTap,
  });

  final PickedPhoto? photo;
  final String initial;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onPrimary;
    final white = theme.colorScheme.surface;
    final picked = photo;

    return Semantics(
      button: true,
      label: picked == null ? 'Pilih foto profil' : 'Ganti foto profil',
      onTap: busy ? null : onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.primary,
                    border: Border.all(color: white, width: 5),
                    image: picked == null
                        ? null
                        : DecorationImage(
                            image: MemoryImage(picked.bytes),
                            fit: BoxFit.cover,
                          ),
                  ),
                  child: picked == null
                      ? Text(
                          initial,
                          style: theme.textTheme.headlineLarge!.copyWith(
                            fontSize: 38,
                            color: ink,
                          ),
                        )
                      : null,
                ),
                Positioned(
                  right: -2,
                  bottom: 0,
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ink,
                      border: Border.all(color: white, width: 3),
                    ),
                    child: busy
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: white,
                            ),
                          )
                        : Icon(
                            Icons.photo_camera_outlined,
                            size: 20,
                            color: white,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Label above a form field, read together with the field by screen readers.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.child,
    this.required = false,
  });

  final String label;
  final bool required;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                label,
                style: theme.textTheme.labelLarge!.copyWith(fontSize: 14),
              ),
              if (required) ...[
                const SizedBox(width: 8),
                Text(
                  'wajib',
                  style: theme.textTheme.bodySmall!.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.icon, this.center = false});

  final String text;
  final IconData? icon;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall!.copyWith(
      fontSize: 12.5,
      height: 1.45,
    );
    return Row(
      mainAxisAlignment: center
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 14, color: style.color),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            text,
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: style,
          ),
        ),
      ],
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message, {this.center = false});

  final String message;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.bodySmall!.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.error,
          ),
        ),
      ),
    );
  }
}

class _PlaceChip extends StatelessWidget {
  const _PlaceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: theme.colorScheme.surface,
      selectedColor: theme.colorScheme.primary,
      // Yellow alone is 1.3:1 on white, so the ink border marks the choice
      side: BorderSide(
        color: selected
            ? theme.colorScheme.onSurface
            : theme.colorScheme.outline,
      ),
      shape: const StadiumBorder(),
      labelStyle: theme.textTheme.labelLarge!.copyWith(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    );
  }
}

/// One of the two modes, as a large radio card.
class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final ink = theme.colorScheme.onSurface;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: Material(
        color: selected ? theme.colorScheme.primary : theme.colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? ink : theme.colorScheme.outline,
            width: 1.5,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 44, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: selected
                            ? theme.colorScheme.surface
                            : colors.fieldFill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 26, color: ink),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium!.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            description,
                            style: theme.textTheme.bodyMedium!.copyWith(
                              fontSize: 14,
                              // Grey on yellow is under 4.5:1, so ink there
                              color: selected ? ink : colors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Positioned(
                  top: 16,
                  right: 14,
                  child: Icon(Icons.check_circle_outline, size: 22, color: ink),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConsentPanel extends StatefulWidget {
  const _ConsentPanel({
    required this.accepted,
    required this.policyLink,
    required this.onOpenPolicy,
    required this.onChanged,
  });

  final bool accepted;
  final TapGestureRecognizer policyLink;
  final VoidCallback onOpenPolicy;
  final ValueChanged<bool> onChanged;

  @override
  State<_ConsentPanel> createState() => _ConsentPanelState();
}

class _ConsentPanelState extends State<_ConsentPanel> {
  bool _linkFocused = false;

  @override
  Widget build(BuildContext context) {
    final accepted = widget.accepted;
    final onChanged = widget.onChanged;
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;
    final ink = theme.colorScheme.onSurface;
    final style = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      color: ink,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fieldFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
        child: Row(
          children: [
            Checkbox(
              value: accepted,
              onChanged: (value) => onChanged(value ?? false),
              activeColor: ink,
              checkColor: theme.colorScheme.surface,
              side: BorderSide(color: ink, width: 1.5),
              semanticLabel:
                  'Saya menyetujui Kebijakan Privasi dan Ketentuan Pinjemin',
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(!accepted),
                // A text link cannot take keyboard focus, so the sentence
                // does: Enter opens the policy. The checkbox already toggles.
                child: FocusableActionDetector(
                  onShowFocusHighlight: (focused) =>
                      setState(() => _linkFocused = focused),
                  actions: {
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) {
                        widget.onOpenPolicy();
                        return null;
                      },
                    ),
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text.rich(
                      TextSpan(
                        text: 'Saya menyetujui ',
                        children: [
                          TextSpan(
                            text: 'Kebijakan Privasi dan Ketentuan Pinjemin',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                              backgroundColor: _linkFocused
                                  ? theme.colorScheme.primary
                                  : null,
                            ),
                            recognizer: widget.policyLink,
                          ),
                        ],
                      ),
                      style: style,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.back,
    required this.next,
    this.backFlex = 1,
    this.nextFlex = 1,
  });

  final Widget back;
  final Widget next;
  final int backFlex;
  final int nextFlex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<PinjeminColors>()!;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Row(
            children: [
              Expanded(flex: backFlex, child: back),
              const SizedBox(width: 10),
              Expanded(flex: nextFlex, child: next),
            ],
          ),
        ),
      ),
    );
  }
}

/// Button text that shrinks instead of wrapping on narrow phones.
class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
  }
}
