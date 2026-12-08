import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/screens/deactivate_account_screen.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';
import 'package:pinjemin_mobile/services/deactivate_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

const goodbye =
    'Akunmu sudah dinonaktifkan. Login lagi dengan SSO UI kapan saja untuk '
    'mengaktifkannya kembali.';
const confirmLabel = 'Saya mengerti dan ingin menonaktifkan akun saya.';
const blockedTitle = 'Kamu belum bisa menonaktifkan akun';

const runningOrder = BlockingTransaction(
  label: 'Kamu punya pesanan terkonfirmasi: Kamera dari Bagas',
  status: 'Terkonfirmasi',
);

/// Answers with [onFetch] and [onDeactivate], counting the calls.
class FakeDeactivateApi extends DeactivateApi {
  FakeDeactivateApi({
    Future<List<BlockingTransaction>> Function()? onFetch,
    Future<String> Function()? onDeactivate,
  }) : onFetch = onFetch ?? (() async => const []),
       onDeactivate = onDeactivate ?? (() async => goodbye),
       super(FakeCookieRequest());

  final Future<List<BlockingTransaction>> Function() onFetch;
  final Future<String> Function() onDeactivate;
  int fetched = 0;
  int deactivated = 0;

  @override
  Future<List<BlockingTransaction>> fetchBlocking() {
    fetched++;
    return onFetch();
  }

  @override
  Future<String> deactivate() {
    deactivated++;
    return onDeactivate();
  }
}

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(mockStoredSession);

  late SessionProvider session;

  /// Opens the screen on top of a home route, as the profile page does.
  Future<void> openScreen(WidgetTester tester, FakeDeactivateApi api) async {
    tester.view.physicalSize = const Size(412, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    session = SessionProvider()..setProfile(sampleProfile());
    // Signing out writes to the stored session, which needs init first
    final request = FakeCookieRequest();
    await tester.runAsync(request.init);
    await pumpSettled(
      tester,
      wrapWithApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DeactivateAccountScreen(api: api),
                ),
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
        request: request,
        session: session,
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
  }

  VoidCallback? deactivateButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

  Future<void> confirmAndDeactivate(WidgetTester tester) async {
    await tester.tap(find.text(confirmLabel));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan akun'));
    await tester.pumpAndSettle();
  }

  testWidgets('waits for the check before showing the page', (tester) async {
    final check = Completer<List<BlockingTransaction>>();
    final api = FakeDeactivateApi(onFetch: () => check.future);
    session = SessionProvider()..setProfile(sampleProfile());
    await tester.pumpWidget(
      wrapWithApp(
        DeactivateAccountScreen(api: api),
        request: FakeCookieRequest(),
        session: session,
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Yang akan terjadi'), findsNothing);

    check.complete(const []);
    await tester.pumpAndSettle();
    expect(find.text('Yang akan terjadi'), findsOneWidget);
  });

  testWidgets('explains what happens and asks for the check first', (
    tester,
  ) async {
    await openScreen(tester, FakeDeactivateApi());

    expect(find.text('Yang akan terjadi'), findsOneWidget);
    expect(find.text('Kamu keluar dari akun ini.'), findsOneWidget);
    expect(find.textContaining('login lewat SSO UI'), findsOneWidget);
    expect(find.text(blockedTitle), findsNothing);
    expect(deactivateButton(tester), isNull);

    await tester.tap(find.text(confirmLabel));
    await tester.pump();
    expect(deactivateButton(tester), isNotNull);

    await tester.tap(find.text(confirmLabel));
    await tester.pump();
    expect(deactivateButton(tester), isNull);
  });

  testWidgets('running transactions block it', (tester) async {
    await openScreen(
      tester,
      FakeDeactivateApi(onFetch: () async => const [runningOrder]),
    );

    expect(find.text(blockedTitle), findsOneWidget);
    expect(find.text(runningOrder.label), findsOneWidget);
    final checkbox = tester.widget<CheckboxListTile>(
      find.byType(CheckboxListTile),
    );
    expect(checkbox.onChanged, isNull);
    expect(deactivateButton(tester), isNull);
  });

  testWidgets('a failed check can be retried', (tester) async {
    var attempt = 0;
    final api = FakeDeactivateApi(
      onFetch: () async {
        if (attempt++ == 0) throw const ApiException(kNetworkErrorMessage);
        return const [];
      },
    );
    await openScreen(tester, api);

    expect(find.text(kNetworkErrorMessage), findsOneWidget);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(api.fetched, 2);
    expect(find.text('Yang akan terjadi'), findsOneWidget);
  });

  testWidgets('an expired session on open signs out', (tester) async {
    await openScreen(
      tester,
      FakeDeactivateApi(
        onFetch: () async => throw const SessionExpiredException(),
      ),
    );

    expect(session.isLoggedIn, isFalse);
    expect(find.byType(DeactivateAccountScreen), findsNothing);
    expect(
      find.text('Sesi kamu berakhir. Silakan masuk kembali.'),
      findsOneWidget,
    );
  });

  testWidgets('Batal goes back without deactivating', (tester) async {
    final api = FakeDeactivateApi();
    await openScreen(tester, api);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    expect(find.byType(DeactivateAccountScreen), findsNothing);
    expect(api.deactivated, 0);
    expect(session.isLoggedIn, isTrue);
  });

  group('deactivating', () {
    testWidgets('signs out and says goodbye', (tester) async {
      final api = FakeDeactivateApi();
      await openScreen(tester, api);

      await confirmAndDeactivate(tester);

      expect(api.deactivated, 1);
      expect(session.isLoggedIn, isFalse);
      expect(find.byType(DeactivateAccountScreen), findsNothing);
      expect(find.text(goodbye), findsOneWidget);
    });

    testWidgets('locks the page while the server answers', (tester) async {
      final answer = Completer<String>();
      final api = FakeDeactivateApi(onDeactivate: () => answer.future);
      await openScreen(tester, api);

      await tester.tap(find.text(confirmLabel));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan akun'));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(deactivateButton(tester), isNull);
      final cancel = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Batal'),
      );
      expect(cancel.onPressed, isNull);
      final checkbox = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(checkbox.onChanged, isNull);

      answer.complete(goodbye);
      await tester.pumpAndSettle();
      expect(api.deactivated, 1);
    });

    testWidgets('a transaction that started meanwhile is shown', (
      tester,
    ) async {
      await openScreen(
        tester,
        FakeDeactivateApi(
          onDeactivate: () async => throw const DeactivationBlockedException(
            'Akun belum bisa dinonaktifkan karena masih ada transaksi berjalan.',
            [runningOrder],
          ),
        ),
      );

      await confirmAndDeactivate(tester);

      expect(find.text(blockedTitle), findsOneWidget);
      expect(find.text(runningOrder.label), findsOneWidget);
      expect(
        find.textContaining('masih ada transaksi berjalan'),
        findsOneWidget,
      );
      final checkbox = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(checkbox.value, isFalse);
      expect(session.isLoggedIn, isTrue);
    });

    testWidgets('another error stays on the page to try again', (tester) async {
      await openScreen(
        tester,
        FakeDeactivateApi(
          onDeactivate: () async =>
              throw const ApiException(kNetworkErrorMessage),
        ),
      );

      await confirmAndDeactivate(tester);

      expect(find.text(kNetworkErrorMessage), findsOneWidget);
      expect(find.byType(DeactivateAccountScreen), findsOneWidget);
      expect(deactivateButton(tester), isNotNull);
      expect(session.isLoggedIn, isTrue);
    });

    testWidgets('an expired session signs out', (tester) async {
      await openScreen(
        tester,
        FakeDeactivateApi(
          onDeactivate: () async => throw const SessionExpiredException(),
        ),
      );

      await confirmAndDeactivate(tester);

      expect(session.isLoggedIn, isFalse);
      expect(find.byType(DeactivateAccountScreen), findsNothing);
      expect(find.text(goodbye), findsNothing);
    });
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    session = SessionProvider()..setProfile(Profile.fromJson(profileJson()));
    await pumpSettled(
      tester,
      wrapWithApp(
        DeactivateAccountScreen(
          api: FakeDeactivateApi(onFetch: () async => const [runningOrder]),
        ),
        request: FakeCookieRequest(),
        session: session,
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Batal'), 200);
    expect(find.text('Batal').hitTestable(), findsOneWidget);
  });
}
