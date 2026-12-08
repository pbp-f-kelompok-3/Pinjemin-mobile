import 'package:flutter/material.dart';
import 'package:pbp_django_auth/pbp_django_auth.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../catalog/catalog_models.dart';
import '../../catalog/catalog_schedule.dart';
import '../../services/private_request.dart';
import '../../services/session_provider.dart';
import '../../services/transaction_api.dart';
import 'transaction_detail_page.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    super.key,
    required this.item,
    required this.canContinue,
  });

  final CatalogItem item;
  final Future<bool> Function() canContinue;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  TransactionApi? _api;
  ({DateTime start, int days})? _lastSchedule;
  String? _draftId;

  Future<void> _save(BuildContext context, DateTime start, int days) async {
    if (_lastSchedule != (start: start, days: days)) {
      _lastSchedule = (start: start, days: days);
      _draftId = const Uuid().v4();
    }
    final session = context.read<SessionProvider>();
    final revision = session.revision;
    final api = _api ??= TransactionApi(context.read<CookieRequest>());
    final order = await privateRequest(
      context,
      () => api.createDraft(
        itemId: widget.item.id,
        draftId: _draftId!,
        start: start,
        days: days,
      ),
    );
    if (!context.mounted ||
        revision != session.revision ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(builder: (_) => TransactionDetailPage(initial: order)),
    );
  }

  @override
  void dispose() {
    _api?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CatalogSchedule(
    item: widget.item,
    canContinue: widget.canContinue,
    saveDraft: _save,
  );
}
