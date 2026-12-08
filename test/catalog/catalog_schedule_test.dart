import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/catalog/catalog_models.dart';
import 'package:pinjemin_mobile/catalog/catalog_schedule.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart' show sampleProfile;
import 'fixtures.dart';

final _now = DateTime.parse('2026-12-31T13:05:00-04:00');
const _summary = 'Ringkasan jadwal';
const _sessionChanged =
    'Sesi berubah. Kembali ke detail barang untuk melanjutkan.';
const _durationError = 'Durasi harus bilangan bulat 1–365 hari.';
const _submit = 'Lihat ringkasan';

Future<void> _mount(
  WidgetTester tester, {
  required Future<bool> Function() canContinue,
  DateTime Function()? now,
  bool free = false,
  bool loggedIn = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 850));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final item = CatalogItem.fromJson({
    ...row(1),
    if (free) 'jenis_penawaran': 'gratis',
  }, Uri.parse(origin));
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) {
        final session = SessionProvider();
        if (loggedIn) session.setProfile(sampleProfile());
        return session;
      },
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => CatalogSchedule(
                      item: item,
                      canContinue: canContinue,
                      now: now ?? () => _now,
                    ),
                  ),
                ),
                child: const Text('Detail barang'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, 'Detail barang');
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _setDate(WidgetTester tester, String input) async {
  await _tap(tester, 'Pilih tanggal mulai');
  await tester.tap(find.byTooltip('Switch to input'));
  await tester.pumpAndSettle();
  final fields = find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields, input);
  await _tap(tester, 'Pilih');
}

Future<void> _setTime(WidgetTester tester, String hour, String minute) async {
  final current = find.textContaining('Jam mulai:');
  if (current.evaluate().isEmpty) {
    await _tap(tester, 'Pilih jam mulai');
  } else {
    await _tap(tester, tester.widget<Text>(current).data!);
  }
  await tester.tap(find.byTooltip('Switch to text input mode'));
  await tester.pumpAndSettle();
  final fields = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.at(0), hour);
  await tester.enterText(fields.at(1), minute);
  await _tap(tester, 'Pilih');
}

Future<void> _enterDuration(WidgetTester tester, String input) async {
  await tester.enterText(find.byType(TextField), input);
  await tester.pump();
}

void main() {
  testWidgets(
    'rejects missing, invalid and too-early WIB input before checking',
    (tester) async {
      var checks = 0;
      await _mount(tester, canContinue: () async => ++checks > 0);
      await _tap(tester, _submit);
      expect(find.text('Pilih tanggal dan jam mulai WIB.'), findsOneWidget);
      expect(find.text(_durationError), findsOneWidget);

      await _setDate(tester, '02/30/2027');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(find.text('Masukkan tanggal yang valid.'), findsOneWidget);
      await _tap(tester, 'Batal');

      await _setDate(tester, '01/02/2027');
      await _setTime(tester, '0', '34');
      await _enterDuration(tester, '1');
      await _tap(tester, _submit);
      expect(
        find.text('Jadwal mulai harus minimal 24 jam 30 menit dari sekarang.'),
        findsOneWidget,
      );

      await _setTime(tester, '0', '35');
      for (final invalid in ['0', '366', '1.5']) {
        await _enterDuration(tester, invalid);
        await _tap(tester, _submit);
        expect(find.text(_durationError), findsOneWidget);
      }
      expect(find.text(_summary), findsNothing);
      expect(checks, 0);
    },
  );

  testWidgets(
    'rental preview at exact WIB boundary is read-only and not kept',
    (tester) async {
      SharedPreferences.setMockInitialValues({'sentinel': 'unchanged'});
      final prefs = await SharedPreferences.getInstance();
      final requests = <String>[];
      final allowance = Completer<bool>();
      await http.runWithClient(
        () async {
          await _mount(
            tester,
            now: _now.toLocal,
            canContinue: () async {
              final response = await http.get(Uri.parse('$origin/eligibility'));
              return response.statusCode == 200 && await allowance.future;
            },
          );
          await _setDate(tester, '01/02/2027');
          await _setTime(tester, '0', '35');
          await _enterDuration(tester, '3');
          expect(find.text('Estimasi total: Rp 31.501,50'), findsOneWidget);
          await _tap(tester, _submit);
          expect(find.text(_summary), findsNothing);
          expect(find.text('Memeriksa kelayakan…'), findsOneWidget);
          expect(requests, ['GET /eligibility']);
          allowance.complete(true);
          await tester.pumpAndSettle();

          expect(find.text(_summary), findsOneWidget);
          expect(find.text('Mulai: 02/01/2027 00:35 WIB'), findsOneWidget);
          expect(
            find.text('Estimasi selesai: 05/01/2027 00:35 WIB'),
            findsOneWidget,
          );
          expect(find.text('Durasi: 3 hari'), findsOneWidget);
          expect(find.text('Estimasi total: Rp 31.501,50'), findsOneWidget);
          expect(find.byType(FilledButton), findsOneWidget);
          await _tap(tester, 'Kembali ke detail');
          await _tap(tester, 'Detail barang');
          expect(find.text('Pilih tanggal mulai'), findsOneWidget);
          expect(find.text('Pilih jam mulai'), findsOneWidget);
          expect(
            tester
                .widget<EditableText>(find.byType(EditableText))
                .controller
                .text,
            isEmpty,
          );
          expect(find.text(_summary), findsNothing);
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(requests, ['GET /eligibility']);
          await prefs.reload();
          expect(prefs.getKeys(), {'sentinel'});
          expect(prefs.getString('sentinel'), 'unchanged');
        },
        () => MockClient((request) async {
          requests.add('${request.method} ${request.url.path}');
          expect(request.method, 'GET');
          expect(request.url.path, '/eligibility');
          return http.Response('', 200);
        }),
      );
    },
  );

  testWidgets('free preview accepts exactly 24 hours and 365 whole days', (
    tester,
  ) async {
    await _mount(tester, free: true, canContinue: () async => true);
    await _setDate(tester, '01/02/2027');
    await _setTime(tester, '0', '05');
    await _enterDuration(tester, '365');
    await _tap(tester, _submit);
    expect(find.text('Mulai: 02/01/2027 00:05 WIB'), findsOneWidget);
    expect(find.text('Estimasi selesai: 02/01/2028 00:05 WIB'), findsOneWidget);
    expect(find.text('Estimasi total: Rp 0'), findsOneWidget);
  });

  testWidgets('keeps inputs on denied recheck and revalidates time on return', (
    tester,
  ) async {
    final secondCheck = Completer<bool>();
    var now = _now;
    var checks = 0;
    await _mount(
      tester,
      now: () => now,
      canContinue: () async => ++checks == 1 ? false : await secondCheck.future,
    );
    await _setDate(tester, '01/02/2027');
    await _setTime(tester, '0', '35');
    await _enterDuration(tester, '1');
    await _tap(tester, _submit);
    expect(find.text('Barang tidak bisa dipinjam saat ini.'), findsOneWidget);
    expect(find.text('Jam mulai: 00:35 WIB'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await _tap(tester, _submit);
    now = now.add(const Duration(seconds: 1));
    secondCheck.complete(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Jadwal mulai harus minimal'), findsOneWidget);
    expect(find.text(_summary), findsNothing);
    expect(checks, 2);
  });

  testWidgets('signed-out entry cannot be reused after signing in', (
    tester,
  ) async {
    await _mount(
      tester,
      loggedIn: false,
      canContinue: () async => throw StateError('Unexpected check'),
    );
    final session = tester
        .element(find.byType(CatalogSchedule))
        .read<SessionProvider>();
    expect(find.text(_sessionChanged), findsOneWidget);
    session.setProfile(sampleProfile());
    await tester.pumpAndSettle();
    expect(find.text(_sessionChanged), findsOneWidget);
    expect(find.text(_submit), findsNothing);
  });

  testWidgets('account revision change suppresses stale recheck and form', (
    tester,
  ) async {
    final pending = Completer<bool>();
    await _mount(tester, canContinue: () => pending.future);
    final session = tester
        .element(find.byType(CatalogSchedule))
        .read<SessionProvider>();
    await _setDate(tester, '01/02/2027');
    await _setTime(tester, '0', '35');
    await _enterDuration(tester, '1');
    await _tap(tester, _submit);
    session.setProfile(
      Profile.fromJson({...sampleProfile().toJson(), 'id': 99}),
    );
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(_sessionChanged), findsOneWidget);
    expect(find.text(_summary), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('logout blocks a picker and also hides a completed preview', (
    tester,
  ) async {
    await _mount(tester, canContinue: () async => true);
    final session = tester
        .element(find.byType(CatalogSchedule))
        .read<SessionProvider>();
    await _tap(tester, 'Pilih tanggal mulai');
    session.clear();
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    await _tap(tester, 'Tutup');
    await _tap(tester, 'Kembali ke detail');

    session.setProfile(sampleProfile());
    await _tap(tester, 'Detail barang');
    await _setDate(tester, '01/02/2027');
    await _setTime(tester, '0', '35');
    await _enterDuration(tester, '1');
    await _tap(tester, _submit);
    expect(find.text(_summary), findsOneWidget);
    session.clear();
    await tester.pumpAndSettle();
    expect(find.text(_summary), findsNothing);
    expect(find.text(_sessionChanged), findsOneWidget);
  });
}
