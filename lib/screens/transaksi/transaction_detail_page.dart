import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../catalog/catalog_models.dart';
import '../../models/transaction.dart';
import '../../services/auth_service.dart';
import '../../services/private_request.dart';
import '../../services/transaction_api.dart';
import '../lokasi/pickup_route_card.dart';

const _wib = Duration(hours: 7);

String _time(DateTime instant) {
  final wib = instant.toUtc().add(_wib);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(wib.day)}/${two(wib.month)}/${wib.year} ${two(wib.hour)}:${two(wib.minute)} WIB';
}

String _money(num total) =>
    'Rp ${total.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

class TransactionDetailPage extends StatefulWidget {
  const TransactionDetailPage({super.key, required this.initial, this.api});

  final RentalTransaction initial;
  final TransactionApi? api;

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

class _TransactionDetailPageState extends State<TransactionDetailPage>
    with WidgetsBindingObserver {
  late final TransactionApi _api;
  late RentalTransaction _order;
  bool _busy = false;
  bool _awaitingPayment = false;
  bool _currentData = false;
  String? _message;
  Future<({CatalogPickupMap? pickupMap, Uri? whatsappUrl})>? _webExtrasFuture;
  String? _webExtrasOrderId;
  String? _webExtrasStatus;

  void _ensureWebExtras() {
    if (!_api.supportsWebPickupFallback ||
        _order.normalizedStatus == 'draft') {
      _webExtrasFuture = null;
      return;
    }
    if (_webExtrasFuture != null &&
        _webExtrasOrderId == _order.id &&
        _webExtrasStatus == _order.normalizedStatus) {
      return;
    }
    _webExtrasOrderId = _order.id;
    _webExtrasStatus = _order.normalizedStatus;
    _webExtrasFuture = _api
        .orderWebExtras(_order.id)
        .catchError((_) => (pickupMap: null, whatsappUrl: null));
  }

  String get _whatsappButtonLabel => switch (_order.role) {
    'borrower' => 'Hubungi pemilik via WhatsApp',
    'owner' => 'Hubungi peminjam via WhatsApp',
    _ => 'Hubungi via WhatsApp',
  };

  Future<void> _openWhatsApp(Uri uri) async {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('WhatsApp tidak dapat dibuka pada perangkat ini.'),
        ),
      );
    }
  }

  bool get _isCurrent => mounted && ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? TransactionApi(context.read<CookieRequest>());
    _order = widget.initial;
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.api == null) _api.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed &&
        _awaitingPayment &&
        _isCurrent &&
        !_busy) {
      _awaitingPayment = false;
      _run(_checkPayment);
    }
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await operation();
    } on ApiException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load(Future<RentalTransaction> Function() request) async {
    final order = await privateRequest(context, request);
    if (!mounted) return;
    setState(() {
      _order = order;
      _message = order.warning;
      _currentData = true;
      _ensureWebExtras();
    });
  }

  Future<void> _refresh() => _run(() => _load(() => _api.detail(_order.id)));

  Future<void> _checkPayment() =>
      _load(() => _api.action(_order.id, 'check-payment'));

  Future<void> _pay() async {
    final url = await privateRequest(context, () => _api.paymentUrl(_order.id));
    if (!_isCurrent) return;
    try {
      _awaitingPayment = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
    } on Exception {
      _awaitingPayment = false;
    }
    if (!_awaitingPayment) {
      throw const ApiException('Halaman pembayaran gagal dibuka.');
    }
    if (_isCurrent) await _load(() => _api.detail(_order.id));
  }

  Future<void> _confirm(String action, String label) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$label?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (accepted != true || !_isCurrent) return;
    await _run(() async {
      if (action == 'delete') {
        await privateRequest(context, () => _api.deleteDraft(_order.id));
        if (mounted && _isCurrent) Navigator.pop(context);
      } else {
        await _load(() => _api.action(_order.id, action));
      }
    });
  }

  Future<void> _edit() async {
    final start = _order.startDate;
    if (start == null) return;
    final schedule = await showDialog<({DateTime start, int days})>(
      context: context,
      builder: (_) => _ScheduleDialog(start: start, days: _order.days ?? 1),
    );
    if (schedule == null || !_isCurrent) return;
    await _run(
      () => _load(() => _api.edit(_order.id, schedule.start, schedule.days)),
    );
  }

  @override
  Widget build(BuildContext context) {
    const labels = {
      'submit': 'Ajukan pesanan',
      'edit': 'Ubah jadwal',
      'pay': 'Bayar via Midtrans Sandbox',
      'check-payment': 'Periksa pembayaran',
      'receive': 'Barang sudah diterima',
      'return': 'Barang sudah dikembalikan',
      'cancel': 'Batalkan pesanan',
      'delete': 'Hapus draft',
    };
    final fields = <String, String>{
      'Status': _order.statusLabel,
      'Dengan': ?_order.partnerName,
      if (_order.startDate case final start?) 'Mulai': _time(start),
      if (_order.endDate case final end?) 'Selesai': _time(end),
      if (_order.days case final days?) 'Durasi': '$days hari',
      if (_order.dailyRate case final rate?) 'Tarif per hari': _money(rate),
      if (_order.total case final total?) 'Total biaya': _money(total),
      if (_order.paymentStatus case final status?)
        'Pembayaran': status == 'lunas' ? 'Lunas' : status,
      if (_order.paymentDeadline case final deadline?)
        if (_order.normalizedStatus == 'pending')
          'Batas bayar': _time(deadline),
      'Titik jemput': ?_order.pickupLocation,
      if (_order.receivedAt case final received?)
        'Diterima pada': _time(received),
      'Pembatalan': ?_order.cancellationReason,
      'Refund': ?_order.refundStatus,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail transaksi'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang pesanan',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              _order.itemName,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            SelectableText('Pesanan #${_order.id}'),
            const SizedBox(height: 16),
            for (final field in fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(field.key)),
                    Expanded(flex: 2, child: Text(field.value)),
                  ],
                ),
              ),
            if (_webExtrasFuture case final future?)
              FutureBuilder<({CatalogPickupMap? pickupMap, Uri? whatsappUrl})>(
                future: future,
                builder: (context, snapshot) {
                  final pickupMap = snapshot.data?.pickupMap;
                  final whatsappUri =
                      _order.whatsappUrl ?? snapshot.data?.whatsappUrl;
                  if (pickupMap == null && whatsappUri == null) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (pickupMap != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 12),
                          child: PickupRouteCard(
                            pickupMap: pickupMap,
                            title: 'Rute Lokasi Penjemputan',
                            areaTitle: _order.pickupLocation ?? pickupMap.label,
                            autoActivateLocation: _api.supportsAutoLocation,
                          ),
                        ),
                      if (whatsappUri != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => _openWhatsApp(whatsappUri),
                            icon: const Icon(Icons.chat_outlined, size: 20),
                            label: Text(_whatsappButtonLabel),
                          ),
                        ),
                    ],
                  );
                },
              )
            else if (_order.whatsappUrl case final whatsappUri?)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _openWhatsApp(whatsappUri),
                  icon: const Icon(Icons.chat_outlined, size: 20),
                  label: Text(_whatsappButtonLabel),
                ),
              ),
            if (_message case final message?) Text(message),
            if (_busy) const LinearProgressIndicator(),
            if (_currentData)
              for (final entry in labels.entries)
                if (_order.actions.contains(entry.key))
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : switch (entry.key) {
                            'edit' => _edit,
                            'pay' => () => _run(_pay),
                            'check-payment' => () => _run(_checkPayment),
                            _ => () => _confirm(entry.key, entry.value),
                          },
                    child: Text(entry.value),
                  ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({required this.start, required this.days});

  final DateTime start;
  final int days;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  final _form = GlobalKey<FormState>();
  late DateTime _start = widget.start.toUtc();
  late int _days = widget.days;

  Future<void> _pickStart() async {
    final now = DateTime.now().toUtc().add(_wib);
    final today = DateTime(now.year, now.month, now.day);
    final current = _start.add(_wib);
    final initial = current.isBefore(today) ? today : current;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(9999, 12, 31),
      helpText: 'Tanggal mulai (WIB)',
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      helpText: 'Jam mulai (WIB)',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || time == null) return;
    setState(
      () => _start = DateTime.utc(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ).subtract(_wib),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ubah jadwal'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton(onPressed: _pickStart, child: Text(_time(_start))),
          TextFormField(
            initialValue: '${widget.days}',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Durasi (hari)'),
            validator: (value) {
              final days = int.tryParse(value?.trim() ?? '');
              return days == null || days < 1 || days > 365
                  ? 'Masukkan 1–365 hari.'
                  : null;
            },
            onSaved: (value) => _days = int.parse(value!.trim()),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Kembali'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          _form.currentState!.save();
          Navigator.pop(context, (start: _start, days: _days));
        },
        child: const Text('Simpan jadwal'),
      ),
    ],
  );
}
