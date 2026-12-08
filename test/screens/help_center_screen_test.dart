import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinjemin_mobile/main.dart';
import 'package:pinjemin_mobile/models/help_content.dart';
import 'package:pinjemin_mobile/screens/help_center_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

const _chatLink = 'https://wa.me/6281234567890?text=Halo%20Pinjemin';

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // The list inside the visible tab (TabBarView only builds the current page)
  Finder tabList() =>
      find.descendant(of: find.byType(TabBarView), matching: find.byType(Scrollable)).last;

  Future<void> pumpHelp(
    WidgetTester tester, {
    String? whatsappUrl,
    UrlOpener? openUrl,
  }) =>
      pumpSettled(
        tester,
        wrapWithApp(
          openUrl == null
              ? const HelpCenterScreen()
              : HelpCenterScreen(openUrl: openUrl),
          request: FakeCookieRequest(
            responders: {
              'GET /bantuan/api/kontak/': (_) => {
                    'status': true,
                    'whatsapp_url': whatsappUrl,
                  },
            },
          ),
        ),
      );

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> scrollToChatButton(WidgetTester tester) =>
      tester.scrollUntilVisible(find.text('Mulai chat'), 300, scrollable: tabList());

  testWidgets('opens on the tutorial with both modes', (tester) async {
    await pumpHelp(tester);

    expect(find.text('Bantuan'), findsOneWidget);
    expect(find.text('Tutorial'), findsOneWidget);
    expect(find.text('Cara meminjam barang'), findsOneWidget);
    expect(find.text(borrowSteps.first.title), findsOneWidget);

    await tester.scrollUntilVisible(find.text(lendSteps.last.title), 200, scrollable: tabList());
    expect(find.text('Cara meminjamkan barang'), findsOneWidget);
  });

  testWidgets('privacy tab lists every policy section', (tester) async {
    await pumpHelp(tester);
    await openTab(tester, 'Privasi');

    expect(find.text('Kebijakan privasi'), findsOneWidget);
    expect(find.text(policyUpdatedAt), findsOneWidget);
    for (var i = 0; i < policySections.length; i++) {
      final title = '${i + 1}. ${policySections[i].title}';
      await tester.scrollUntilVisible(find.text(title), 200, scrollable: tabList());
      expect(find.text(title), findsOneWidget);
    }
  });

  testWidgets('FAQ answers open on tap', (tester) async {
    await pumpHelp(tester);
    await openTab(tester, 'FAQ');

    final first = faqItems.first;
    expect(find.text(first.question), findsOneWidget);
    expect(find.text(first.answer), findsNothing);

    await tester.tap(find.text(first.question));
    await tester.pumpAndSettle();
    expect(find.text(first.answer), findsOneWidget);
  });

  testWidgets('tab labels are dark text, never yellow', (tester) async {
    await pumpHelp(tester);

    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    final theme = Theme.of(tester.element(find.byType(TabBar)));
    expect(tabBar.labelColor, theme.colorScheme.onSurface);
    expect(tabBar.indicatorColor, theme.colorScheme.primary);
  });

  test('help text only describes features that exist', () {
    final text = [
      for (final step in [...borrowSteps, ...lendSteps]) '${step.title} ${step.body}',
      policyIntro,
      for (final section in policySections) ...[
        section.title,
        section.intro ?? '',
        ...section.points,
      ],
      for (final item in faqItems) '${item.question} ${item.answer}',
    ].join(' ').toLowerCase();

    for (final removed in ['qr', 'escrow', 'asuransi', 'deposit', 'revisi']) {
      expect(text, isNot(contains(removed)), reason: removed);
    }
    expect(text, contains('30 menit'));
    expect(text, contains('24 jam'));
  });

  testWidgets('no Customer Care card until the admin sets a number', (tester) async {
    await pumpHelp(tester);

    for (final tab in ['Tutorial', 'FAQ']) {
      await openTab(tester, tab);
      await tester.drag(tabList(), const Offset(0, -10000));
      await tester.pumpAndSettle();
      expect(find.text('Ada masalah dengan transaksi?'), findsNothing, reason: tab);
      expect(find.text('Mulai chat'), findsNothing, reason: tab);
    }
  });

  testWidgets('a failed request keeps the card hidden', (tester) async {
    // No fake response for the contact endpoint, so the request throws
    await pumpSettled(
      tester,
      wrapWithApp(const HelpCenterScreen(), request: FakeCookieRequest()),
    );

    await openTab(tester, 'FAQ');
    await tester.drag(tabList(), const Offset(0, -10000));
    await tester.pumpAndSettle();
    expect(find.text('Mulai chat'), findsNothing);
  });

  testWidgets('every tab ends with the Customer Care card', (tester) async {
    await pumpHelp(tester, whatsappUrl: _chatLink, openUrl: (_) async => true);

    for (final tab in ['Tutorial', 'Privasi', 'FAQ']) {
      await openTab(tester, tab);
      await scrollToChatButton(tester);
      expect(find.text('Ada masalah dengan transaksi?'), findsOneWidget, reason: tab);
      expect(find.text('Customer Care Pinjemin'), findsOneWidget, reason: tab);
      expect(find.text('Lewat WhatsApp'), findsOneWidget, reason: tab);
    }
  });

  testWidgets('Mulai chat opens the WhatsApp link from the server', (tester) async {
    final opened = <Uri>[];
    await pumpHelp(
      tester,
      whatsappUrl: _chatLink,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await openTab(tester, 'FAQ');
    await scrollToChatButton(tester);

    await tester.tap(find.text('Mulai chat'));
    await tester.pumpAndSettle();

    expect(opened, [Uri.parse(_chatLink)]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says so when no app can open WhatsApp', (tester) async {
    await pumpHelp(tester, whatsappUrl: _chatLink, openUrl: (_) async => false);
    await openTab(tester, 'FAQ');
    await scrollToChatButton(tester);

    await tester.tap(find.text('Mulai chat'));
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp tidak bisa dibuka. Coba lagi nanti.'), findsOneWidget);
  });

  testWidgets('says so when opening the link fails', (tester) async {
    await pumpHelp(
      tester,
      whatsappUrl: _chatLink,
      openUrl: (_) => throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
    );
    await openTab(tester, 'FAQ');
    await scrollToChatButton(tester);

    await tester.tap(find.text('Mulai chat'));
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp tidak bisa dibuka. Coba lagi nanti.'), findsOneWidget);
  });

  testWidgets('chat button is WhatsApp green with dark text', (tester) async {
    await pumpHelp(tester, whatsappUrl: _chatLink, openUrl: (_) async => true);
    await openTab(tester, 'FAQ');
    await scrollToChatButton(tester);

    final button = find.ancestor(
      of: find.text('Mulai chat'),
      matching: find.byWidgetPredicate((widget) => widget is ElevatedButton),
    );
    final material = tester.widget<Material>(
      find.descendant(of: button, matching: find.byType(Material)).first,
    );
    expect(material.color, PinjeminColors.light.whatsapp);
    expect(material.textStyle?.color, PinjeminTheme.ink);
  });
}
