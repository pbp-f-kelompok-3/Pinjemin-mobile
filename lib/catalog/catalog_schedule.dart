import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/session_provider.dart';
import 'catalog_models.dart';

const _wibOffset = Duration(hours: 7);
const _sessionMessage =
    'Sesi berubah. Kembali ke detail barang untuk melanjutkan.';
const _previewNotice =
    'Ini hanya pratinjau. Jadwal tidak dipesan dan ketersediaan atau bentrok '
    'pada tanggal pilihan belum diperiksa.';

class CatalogSchedule extends StatefulWidget {
  const CatalogSchedule({
    super.key,
    required this.item,
    required this.canContinue,
    this.now,
    this.saveDraft,
  });

  final CatalogItem item;
  final Future<bool> Function() canContinue;
  final DateTime Function()? now;
  final Future<void> Function(BuildContext, DateTime, int)? saveDraft;

  @override
  State<CatalogSchedule> createState() => _CatalogScheduleState();
}

class _CatalogScheduleState extends State<CatalogSchedule> {
  SessionProvider? _session;
  int? _revision;
  bool _entered = false;
  bool _checking = false;
  bool _showErrors = false;
  String? _checkError;
  DateTime? _date;
  TimeOfDay? _time;
  final _duration = TextEditingController();
  ({DateTime startUtc, int days})? _preview;

  bool get _free => widget.item.jenisPenawaran == 'gratis';
  String get _leadLabel => _free ? '24 jam' : '24 jam 30 menit';
  DateTime get _nowUtc => (widget.now ?? DateTime.now)().toUtc();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.watch<SessionProvider?>();
    if (!_entered) {
      _entered = true;
      _session = session;
      _revision = session?.isLoggedIn == true ? session!.revision : null;
    }
  }

  @override
  void dispose() {
    _duration.dispose();
    super.dispose();
  }

  bool _ownsSession(SessionProvider? session) =>
      _revision != null &&
      identical(session, _session) &&
      session?.isLoggedIn == true &&
      session?.revision == _revision;

  bool get _canUsePage =>
      mounted &&
      _ownsSession(context.read<SessionProvider?>()) &&
      ModalRoute.of(context)?.isCurrent == true;

  DateTime _earliestStart(DateTime nowUtc) =>
      nowUtc.add(Duration(hours: 24, minutes: _free ? 0 : 30));

  DateTime _earliestPickerMinute(DateTime nowUtc) {
    final minimum = _earliestStart(nowUtc).add(_wibOffset);
    final minute = DateTime.utc(
      minimum.year,
      minimum.month,
      minimum.day,
      minimum.hour,
      minimum.minute,
    );
    return minimum == minute ? minute : minute.add(const Duration(minutes: 1));
  }

  DateTime? get _startUtc {
    final date = _date;
    final time = _time;
    if (date == null || time == null) return null;
    return DateTime.utc(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).subtract(_wibOffset);
  }

  int? get _days {
    final input = _duration.text.trim();
    if (!RegExp(r'^[0-9]+$').hasMatch(input)) return null;
    final days = int.tryParse(input);
    return days != null && days >= 1 && days <= 365 ? days : null;
  }

  Widget _guardPicker(BuildContext context, Widget? child) => ListenableBuilder(
    listenable: _session!,
    builder: (context, _) => _ownsSession(_session)
        ? child!
        : AlertDialog(
            content: const Text(_sessionMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Tutup'),
              ),
            ],
          ),
  );

  Future<void> _pickDate() async {
    if (!_canUsePage || _checking) return;
    final now = _nowUtc;
    final todayWib = now.add(_wibOffset);
    final minimum = _earliestPickerMinute(now);
    final firstDay = DateTime.utc(minimum.year, minimum.month, minimum.day);
    final date = _date;
    final selected = await showDatePicker(
      context: context,
      builder: _guardPicker,
      currentDate: todayWib,
      initialDate: date != null && !date.isBefore(firstDay) ? date : firstDay,
      firstDate: firstDay,
      lastDate: DateTime.utc(9999, 12, 31),
      helpText: 'Pilih tanggal mulai (WIB)',
      errorFormatText: 'Masukkan tanggal yang valid.',
      errorInvalidText: 'Tanggal mulai di luar rentang.',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!_canUsePage || selected == null) return;
    setState(() {
      _date = DateTime.utc(selected.year, selected.month, selected.day);
      _checkError = null;
    });
  }

  Future<void> _pickTime() async {
    if (!_canUsePage || _checking) return;
    final suggested = _earliestPickerMinute(_nowUtc);
    final selected = await showTimePicker(
      context: context,
      builder: (context, child) => _guardPicker(
        context,
        MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      ),
      initialTime: _time ?? TimeOfDay.fromDateTime(suggested),
      helpText: 'Pilih jam mulai (WIB)',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (!_canUsePage || selected == null) return;
    setState(() {
      _time = selected;
      _checkError = null;
    });
  }

  Future<void> _continue() async {
    if (!_canUsePage || _checking) return;
    FocusScope.of(context).unfocus();
    final start = _startUtc;
    final days = _days;
    setState(() {
      _showErrors = true;
      _checkError = null;
    });
    if (start == null ||
        days == null ||
        start.isBefore(_earliestStart(_nowUtc))) {
      return;
    }

    setState(() => _checking = true);
    try {
      final allowed = await widget.canContinue();
      if (!_canUsePage) return;
      if (!allowed) {
        setState(() => _checkError = 'Barang tidak bisa dipinjam saat ini.');
      } else if (!start.isBefore(_earliestStart(_nowUtc))) {
        setState(() => _preview = (startUtc: start, days: days));
      }
    } on Exception {
      if (_canUsePage) {
        setState(() => _checkError = 'Kelayakan gagal diperiksa. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _save(DateTime start, int days) async {
    if (!_canUsePage || _checking) return;
    setState(() {
      _checking = true;
      _checkError = null;
    });
    try {
      await widget.saveDraft!(context, start, days);
    } on ApiException catch (error) {
      if (_canUsePage) setState(() => _checkError = error.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  String _total(int days) {
    final cents = _free ? 0 : (widget.item.tarifPerHari * 100).round() * days;
    final whole = (cents ~/ 100).toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    final fraction = cents % 100;
    return 'Rp $whole${fraction == 0 ? '' : ',${_two(fraction)}'}';
  }

  void _back() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider?>();
    final preview = _preview;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.saveDraft == null ? 'Pilih jadwal (pratinjau)' : 'Checkout',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (!_ownsSession(session)) ...[
              const Text(_sessionMessage),
              TextButton(
                onPressed: _back,
                child: const Text('Kembali ke detail'),
              ),
            ] else ...[
              Text(
                widget.item.nama,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text('${widget.item.jenisLabel} · ${widget.item.tarifLabel}'),
              const SizedBox(height: 12),
              if (widget.saveDraft == null) const Text(_previewNotice),
              const SizedBox(height: 16),
              if (preview == null)
                ..._form(context)
              else ...[
                Text(
                  'Ringkasan jadwal',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('Mulai: ${_formatWib(preview.startUtc)}'),
                Text('Durasi: ${preview.days} hari'),
                ..._estimates(preview.startUtc, preview.days),
                if (_checkError case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (widget.saveDraft != null) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _checking
                        ? null
                        : () => _save(preview.startUtc, preview.days),
                    child: Text(_checking ? 'Menyimpan…' : 'Simpan draft'),
                  ),
                  TextButton(
                    onPressed: _checking
                        ? null
                        : () => setState(() {
                            _preview = null;
                            _checkError = null;
                          }),
                    child: const Text('Ubah jadwal'),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _checking ? null : _back,
                  child: const Text('Kembali ke detail'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _estimates(DateTime startUtc, int days) => [
    Text('Estimasi selesai: ${_formatWib(startUtc.add(Duration(days: days)))}'),
    Text('Estimasi total: ${_total(days)}'),
  ];

  List<Widget> _form(BuildContext context) {
    final minimum = _earliestStart(_nowUtc);
    final start = _startUtc;
    final time = _time;
    final date = _date;
    final days = _days;
    final tooEarly = start?.isBefore(minimum) ?? false;
    final timingError = !_showErrors
        ? null
        : start == null
        ? 'Pilih tanggal dan jam mulai WIB.'
        : tooEarly
        ? 'Jadwal mulai harus minimal $_leadLabel dari sekarang.'
        : null;
    final errorStyle = TextStyle(color: Theme.of(context).colorScheme.error);
    return [
      Text('Mulai minimal $_leadLabel dari sekarang (WIB).'),
      const Text('1 hari = 24 jam.'),
      OutlinedButton(
        onPressed: _checking ? null : _pickDate,
        child: Text(
          date == null
              ? 'Pilih tanggal mulai'
              : 'Tanggal mulai: ${_formatDate(date)}',
        ),
      ),
      OutlinedButton(
        onPressed: _checking ? null : _pickTime,
        child: Text(
          time == null
              ? 'Pilih jam mulai'
              : 'Jam mulai: ${_two(time.hour)}:${_two(time.minute)} WIB',
        ),
      ),
      if (timingError != null) Text(timingError, style: errorStyle),
      const SizedBox(height: 8),
      TextField(
        controller: _duration,
        enabled: !_checking,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Durasi (hari)',
          helperText: '1–365 hari',
          errorText: _showErrors && days == null
              ? 'Durasi harus bilangan bulat 1–365 hari.'
              : null,
        ),
        onChanged: (_) => setState(() => _checkError = null),
      ),
      const SizedBox(height: 12),
      if (start != null && !tooEarly && days != null)
        ..._estimates(start, days),
      if (_checkError case final error?) Text(error, style: errorStyle),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _checking ? null : _continue,
        child: Text(_checking ? 'Memeriksa kelayakan…' : 'Lihat ringkasan'),
      ),
    ];
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

String _formatDate(DateTime date) =>
    '${_two(date.day)}/${_two(date.month)}/${date.year}';

String _formatWib(DateTime instant) {
  final wib = instant.toUtc().add(_wibOffset);
  return '${_formatDate(wib)} ${_two(wib.hour)}:${_two(wib.minute)} WIB';
}
