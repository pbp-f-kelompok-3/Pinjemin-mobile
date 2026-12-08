import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinjemin_mobile/models/help_content.dart';
import 'package:pinjemin_mobile/models/profile.dart';
import 'package:pinjemin_mobile/screens/onboarding_screen.dart';
import 'package:pinjemin_mobile/services/auth_service.dart';
import 'package:pinjemin_mobile/services/onboarding_api.dart';
import 'package:pinjemin_mobile/services/session_provider.dart';

import '../helpers/fakes.dart';

/// A real 1x1 PNG, so the chosen photo can be drawn.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const consentMessage =
    'Kamu harus menyetujui Kebijakan Privasi dan Ketentuan Pinjemin.';

/// Records what the screen sends. Answers with [reply], or by default with the
/// profile marked onboarded.
class FakeOnboardingApi extends OnboardingApi {
  FakeOnboardingApi(super.request, {this.reply});

  final Future<Profile> Function()? reply;
  final List<Map<String, Object?>> sent = [];

  @override
  Future<Profile> submit({
    required String phone,
    required String location,
    required String bio,
    required String mode,
    PickedPhoto? photo,
  }) {
    sent.add({
      'phone': phone,
      'location': location,
      'bio': bio,
      'mode': mode,
      'photo': photo,
    });
    return reply?.call() ??
        Future.value(Profile.fromJson(profileJson(mode: mode)));
  }
}

/// The profile right after the first SSO login: nothing filled in yet.
Map<String, dynamic> newAccount() => {
  ...profileJson(isOnboarded: false),
  'phone': '',
  'location': '',
  'bio': '',
};

typedef Pumped = ({
  SessionProvider session,
  FakeCookieRequest request,
  FakeOnboardingApi api,
});

Finder field(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

final phoneField = field('08123456789');
final locationField = field('Ketik atau pilih di bawah');
final bioField = field('Ceritakan sedikit tentang kamu');

void main() {
  setUpAll(setUpTestEnvironment);
  setUp(mockStoredSession);

  Future<Pumped> pumpOnboarding(
    WidgetTester tester, {
    Map<String, dynamic>? profile,
    Future<Profile> Function()? reply,
    PhotoPicker? pickPhoto,
  }) async {
    // A common phone size, so each step fits without scrolling
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final request = FakeCookieRequest();
    await request.init();
    final session = SessionProvider()
      ..setProfile(Profile.fromJson(profile ?? newAccount()));
    final api = FakeOnboardingApi(request, reply: reply);
    await pumpSettled(
      tester,
      wrapWithApp(
        OnboardingScreen(api: api, pickPhoto: pickPhoto ?? () async => null),
        request: request,
        session: session,
      ),
    );
    return (session: session, request: request, api: api);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Android's back button or gesture.
  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> toModeStep(WidgetTester tester) async {
    await tapText(tester, 'Lanjut');
    await tester.enterText(phoneField, '08123456789');
    await tapText(tester, 'Lanjut');
  }

  Future<void> acceptAndSave(WidgetTester tester) async {
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tapText(tester, 'Mulai pakai Pinjemin');
  }

  String textOf(WidgetTester tester, Finder finder) =>
      tester.widget<TextField>(finder).controller!.text;

  Color background(WidgetTester tester) =>
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor!;

  ColorScheme scheme(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(OnboardingScreen))).colorScheme;

  bool isChecked(WidgetTester tester, String mode) => tester
      .widget<Semantics>(
        find.ancestor(
          of: find.text(mode),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.inMutuallyExclusiveGroup == true,
          ),
        ),
      )
      .properties
      .checked!;

  bool isAccepted(WidgetTester tester) =>
      tester.widget<Checkbox>(find.byType(Checkbox)).value!;

  bool chipSelected(WidgetTester tester, String place) => tester
      .widget<FilterChip>(find.widgetWithText(FilterChip, place))
      .selected;

  Future<void> tapChip(WidgetTester tester, String place) async {
    await tester.tap(find.widgetWithText(FilterChip, place));
    await tester.pump();
  }

  group('welcome step', () {
    testWidgets('greets the user by first name on yellow', (tester) async {
      await pumpOnboarding(tester);

      expect(find.text('Halo, Roisul.'), findsOneWidget);
      expect(find.text('Selamat datang di Pinjemin.'), findsOneWidget);
      expect(find.text('Terverifikasi lewat SSO UI'), findsOneWidget);
      expect(find.bySemanticsLabel('Pinjemin'), findsOneWidget);
      expect(find.bySemanticsLabel('Langkah 1 dari 3'), findsOneWidget);
      expect(background(tester), scheme(tester).primary);
    });

    testWidgets('the logo turns one color on yellow, with no box', (
      tester,
    ) async {
      await pumpOnboarding(tester);

      final logo = tester.widget<Image>(
        find.image(const AssetImage('assets/images/logo.png')),
      );
      expect(logo.color, scheme(tester).onPrimary);
      expect(logo.colorBlendMode, BlendMode.srcIn);
      expect(
        find.ancestor(
          of: find.byWidget(logo),
          matching: find.byType(DecoratedBox),
        ),
        findsNothing,
      );
    });

    testWidgets('Lanjut opens the profile step', (tester) async {
      await pumpOnboarding(tester);
      await tapText(tester, 'Lanjut');

      expect(find.text('Lengkapi profil kamu'), findsOneWidget);
      expect(find.bySemanticsLabel('Langkah 2 dari 3'), findsOneWidget);
      expect(find.text('Roisul Umam'), findsOneWidget);
      expect(
        find.text('2506620210, dari SSO UI, tidak bisa diubah'),
        findsOneWidget,
      );
      expect(find.text('R'), findsOneWidget);
      expect(find.bySemanticsLabel('Pilih foto profil'), findsOneWidget);
      expect(background(tester), scheme(tester).surface);
    });
  });

  group('profile step', () {
    testWidgets('needs a WhatsApp number the server accepts', (tester) async {
      await pumpOnboarding(tester);
      await tapText(tester, 'Lanjut');

      await tapText(tester, 'Lanjut');
      expect(find.text('Nomor WhatsApp wajib diisi.'), findsOneWidget);
      expect(find.text('Lengkapi profil kamu'), findsOneWidget);

      // Typing clears the error; Material fades it out
      await tester.enterText(phoneField, '0812');
      await tester.pumpAndSettle();
      expect(find.text('Nomor WhatsApp wajib diisi.'), findsNothing);

      await tapText(tester, 'Lanjut');
      expect(
        find.text('Nomor WhatsApp tidak valid. Contoh: 08123456789.'),
        findsOneWidget,
      );

      await tester.enterText(phoneField, '+62 812-3456-7890');
      await tapText(tester, 'Lanjut');
      expect(find.text('Mau mulai sebagai apa?'), findsOneWidget);
    });

    testWidgets('place chips add and remove meeting points', (tester) async {
      await pumpOnboarding(tester);
      await tapText(tester, 'Lanjut');

      await tapChip(tester, 'Stasiun UI');
      await tapChip(tester, 'Perpustakaan UI');
      expect(textOf(tester, locationField), 'Stasiun UI, Perpustakaan UI');
      expect(chipSelected(tester, 'Stasiun UI'), isTrue);
      expect(chipSelected(tester, 'Masjid UI'), isFalse);

      await tapChip(tester, 'Stasiun UI');
      expect(textOf(tester, locationField), 'Perpustakaan UI');
      expect(chipSelected(tester, 'Stasiun UI'), isFalse);

      await tester.enterText(locationField, 'Kantin Fasilkom, masjid ui');
      await tester.pump();
      expect(chipSelected(tester, 'Masjid UI'), isTrue);
      expect(chipSelected(tester, 'Perpustakaan UI'), isFalse);
    });

    testWidgets('keeps what the account already has', (tester) async {
      await pumpOnboarding(
        tester,
        profile: profileJson(mode: 'seller', isOnboarded: false),
      );
      await tapText(tester, 'Lanjut');

      expect(textOf(tester, phoneField), '08123456789');
      expect(textOf(tester, locationField), 'Kantin Fasilkom');
      expect(textOf(tester, bioField), 'Suka kucing.');
      expect(chipSelected(tester, 'Stasiun UI'), isFalse);

      await tapText(tester, 'Lanjut');
      expect(isChecked(tester, 'Minjemin'), isTrue);
    });
  });

  group('photo', () {
    Future<void> pick(WidgetTester tester, String label) async {
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
    }

    testWidgets('a picked photo replaces the initial and is sent', (
      tester,
    ) async {
      final photo = PickedPhoto(name: 'saya.png', bytes: tinyPng);
      final pumped = await pumpOnboarding(
        tester,
        profile: profileJson(isOnboarded: false),
        pickPhoto: () async => photo,
      );
      await tapText(tester, 'Lanjut');

      await pick(tester, 'Pilih foto profil');
      expect(find.bySemanticsLabel('Ganti foto profil'), findsOneWidget);
      expect(find.text('R'), findsNothing);

      await tapText(tester, 'Lanjut');
      await acceptAndSave(tester);
      expect(pumped.api.sent.single['photo'], same(photo));
    });

    testWidgets('refuses a photo the server would refuse', (tester) async {
      final big = Uint8List(kMaxProfilePhotoBytes + 1)
        ..setAll(0, [0xff, 0xd8, 0xff]);
      final picks = [
        PickedPhoto(name: 'besar.jpg', bytes: big),
        PickedPhoto(
          name: 'animasi.gif',
          bytes: Uint8List.fromList([71, 73, 70]),
        ),
        PickedPhoto(name: 'saya.png', bytes: tinyPng),
      ];
      await pumpOnboarding(tester, pickPhoto: () async => picks.removeAt(0));
      await tapText(tester, 'Lanjut');

      await pick(tester, 'Pilih foto profil');
      expect(find.text('Ukuran foto maksimal 10 MB.'), findsOneWidget);
      expect(find.bySemanticsLabel('Pilih foto profil'), findsOneWidget);

      await pick(tester, 'Pilih foto profil');
      expect(find.text('Ukuran foto maksimal 10 MB.'), findsNothing);
      expect(
        find.text('Format foto harus JPG, JPEG, atau PNG.'),
        findsOneWidget,
      );

      await pick(tester, 'Pilih foto profil');
      expect(find.text('Format foto harus JPG, JPEG, atau PNG.'), findsNothing);
      expect(find.bySemanticsLabel('Ganti foto profil'), findsOneWidget);
    });

    testWidgets('a picker that fails shows a message', (tester) async {
      await pumpOnboarding(
        tester,
        pickPhoto: () async => throw PlatformException(code: 'denied'),
      );
      await tapText(tester, 'Lanjut');

      await pick(tester, 'Pilih foto profil');

      expect(find.text('Foto belum dapat dibuka. Coba lagi.'), findsOneWidget);
    });

    testWidgets('waits for the picker and ignores a second tap', (
      tester,
    ) async {
      final picking = Completer<PickedPhoto?>();
      var opened = 0;
      await pumpOnboarding(
        tester,
        pickPhoto: () {
          opened++;
          return picking.future;
        },
      );
      await tapText(tester, 'Lanjut');

      await tester.tap(find.bySemanticsLabel('Pilih foto profil'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Pilih foto profil'));
      await tester.pump();
      expect(opened, 1);

      // Cancelling the picker changes nothing
      picking.complete(null);
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel('Pilih foto profil'), findsOneWidget);
    });
  });

  group('mode step', () {
    testWidgets('starts as Minjem and can switch to Minjemin', (tester) async {
      await pumpOnboarding(tester);
      await toModeStep(tester);

      expect(find.bySemanticsLabel('Langkah 3 dari 3'), findsOneWidget);
      expect(find.text('Bisa diganti kapan saja.'), findsOneWidget);
      expect(isChecked(tester, 'Minjem'), isTrue);
      expect(isChecked(tester, 'Minjemin'), isFalse);

      await tester.tap(find.text('Minjemin'));
      await tester.pump();

      expect(isChecked(tester, 'Minjem'), isFalse);
      expect(isChecked(tester, 'Minjemin'), isTrue);
      final card = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Minjemin'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(card.color, scheme(tester).primary);
    });

    testWidgets('consent is needed before saving', (tester) async {
      final pumped = await pumpOnboarding(tester);
      await toModeStep(tester);

      await tapText(tester, 'Mulai pakai Pinjemin');
      expect(find.text(consentMessage), findsOneWidget);
      expect(pumped.api.sent, isEmpty);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(isAccepted(tester), isTrue);
      expect(find.text(consentMessage), findsNothing);

      // The sentence ticks the box too
      await tester.tapOnText(find.textRange.ofSubstring('Saya menyetujui'));
      await tester.pump();
      expect(isAccepted(tester), isFalse);
    });

    testWidgets('the policy link opens the policy without ticking the box', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      await toModeStep(tester);

      await tester.tapOnText(
        find.textRange.ofSubstring('Kebijakan Privasi dan Ketentuan Pinjemin'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kebijakan privasi'), findsOneWidget);
      expect(find.text(policyUpdatedAt), findsOneWidget);

      await tapText(tester, 'Tutup');
      expect(find.text('Kebijakan privasi'), findsNothing);
      expect(isAccepted(tester), isFalse);
    });
  });

  group('keyboard and states', () {
    testWidgets('Enter on the consent sentence opens the policy', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      await toModeStep(tester);

      // Any key press puts Flutter in keyboard mode, where focus is drawn
      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      Focus.of(tester.element(find.textContaining('Saya menyetujui')))
          .requestFocus();
      await tester.pump();
      TextSpan? link;
      tester
          .widget<RichText>(
            find.descendant(
              of: find.byType(FocusableActionDetector),
              matching: find.byType(RichText),
            ),
          )
          .text
          .visitChildren((span) {
            if (span is TextSpan &&
                span.text == 'Kebijakan Privasi dan Ketentuan Pinjemin') {
              link = span;
            }
            return link == null;
          });
      expect(link!.style!.backgroundColor, scheme(tester).primary);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text(policyUpdatedAt), findsOneWidget);
      expect(isAccepted(tester), isFalse);
    });

    testWidgets('a chosen place chip has an ink border', (tester) async {
      await pumpOnboarding(tester);
      await tapText(tester, 'Lanjut');
      await tapChip(tester, 'Stasiun UI');

      BorderSide sideOf(String place) => tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, place))
          .side!;
      expect(sideOf('Stasiun UI').color, scheme(tester).onSurface);
      expect(sideOf('Masjid UI').color, scheme(tester).outline);
    });
  });

  group('saving', () {
    testWidgets('sends the form and fills the session', (tester) async {
      final pumped = await pumpOnboarding(tester);
      await tapText(tester, 'Lanjut');
      await tester.enterText(phoneField, ' 0812-3456-7890 ');
      await tapChip(tester, 'Stasiun UI');
      await tester.enterText(bioField, '  Mahasiswa Fasilkom.  ');
      await tapText(tester, 'Lanjut');
      await tester.tap(find.text('Minjemin'));
      await acceptAndSave(tester);

      expect(pumped.api.sent.single, {
        'phone': '0812-3456-7890',
        'location': 'Stasiun UI',
        'bio': 'Mahasiswa Fasilkom.',
        'mode': 'seller',
        'photo': null,
      });
      expect(pumped.session.profile!.isOnboarded, isTrue);
      expect(pumped.session.isSeller, isTrue);
      expect(
        find.text('Profil tersimpan. Selamat datang di Pinjemin.'),
        findsOneWidget,
      );
    });

    testWidgets('locks the buttons while the server works', (tester) async {
      final saving = Completer<Profile>();
      final pumped = await pumpOnboarding(
        tester,
        profile: profileJson(isOnboarded: false),
        reply: () => saving.future,
      );
      await tapText(tester, 'Lanjut');
      await tapText(tester, 'Lanjut');
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('Mulai pakai Pinjemin'));
      await tester.pump();

      expect(find.text('Menyimpan…'), findsOneWidget);
      final buttons = tester.widgetList<ButtonStyleButton>(
        find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
      );
      expect(buttons.map((button) => button.onPressed), everyElement(isNull));
      await systemBack(tester);
      expect(find.text('Mau mulai sebagai apa?'), findsOneWidget);

      saving.complete(Profile.fromJson(profileJson()));
      await tester.pumpAndSettle();
      expect(pumped.api.sent, hasLength(1));
      expect(find.text('Menyimpan…'), findsNothing);
    });

    testWidgets('ignores an answer that comes after signing out', (
      tester,
    ) async {
      final saving = Completer<Profile>();
      final pumped = await pumpOnboarding(
        tester,
        profile: profileJson(isOnboarded: false),
        reply: () => saving.future,
      );
      await tapText(tester, 'Lanjut');
      await tapText(tester, 'Lanjut');
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('Mulai pakai Pinjemin'));
      await tester.pump();

      pumped.session.clear();
      saving.complete(Profile.fromJson(profileJson()));
      await tester.pumpAndSettle();

      expect(pumped.session.profile, isNull);
      expect(
        find.text('Profil tersimpan. Selamat datang di Pinjemin.'),
        findsNothing,
      );
    });
  });

  group('server errors', () {
    Future<Pumped> saveWith(WidgetTester tester, Object error) async {
      final pumped = await pumpOnboarding(
        tester,
        profile: profileJson(isOnboarded: false),
        reply: () => Future.error(error),
      );
      await tapText(tester, 'Lanjut');
      await tapText(tester, 'Lanjut');
      await acceptAndSave(tester);
      return pumped;
    }

    testWidgets('profile field errors go back to the profile step', (
      tester,
    ) async {
      const phoneError = 'Nomor WhatsApp tidak valid. Contoh: 08123456789.';
      await saveWith(
        tester,
        const OnboardingException(
          phoneError,
          fieldErrors: {
            'phone': phoneError,
            'photo': 'Ukuran foto maksimal 10 MB.',
          },
        ),
      );

      expect(find.text('Lengkapi profil kamu'), findsOneWidget);
      expect(find.text(phoneError), findsOneWidget);
      expect(find.text('Ukuran foto maksimal 10 MB.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('mode and consent errors stay on the last step', (
      tester,
    ) async {
      await saveWith(
        tester,
        const OnboardingException(
          'Pilih mode yang tersedia.',
          fieldErrors: {
            'mode': 'Pilih mode yang tersedia.',
            'accept_privacy': consentMessage,
          },
        ),
      );

      expect(find.text('Mau mulai sebagai apa?'), findsOneWidget);
      expect(find.text('Pilih mode yang tersedia.'), findsOneWidget);
      expect(find.text(consentMessage), findsOneWidget);

      await tester.tap(find.text('Minjemin'));
      await tester.pump();
      expect(find.text('Pilih mode yang tersedia.'), findsNothing);
    });

    testWidgets('any other refusal shows its message', (tester) async {
      await saveWith(
        tester,
        const OnboardingException('Profil belum bisa disimpan. Coba lagi.'),
      );

      expect(
        find.widgetWithText(SnackBar, 'Profil belum bisa disimpan. Coba lagi.'),
        findsOneWidget,
      );
      expect(find.text('Mau mulai sebagai apa?'), findsOneWidget);
    });

    testWidgets('an expired session signs the user out', (tester) async {
      final pumped = await pumpOnboarding(
        tester,
        profile: profileJson(isOnboarded: false),
        reply: () => Future.error(const SessionExpiredException()),
      );
      expect(pumped.request.loggedIn, isTrue);
      await tapText(tester, 'Lanjut');
      await tapText(tester, 'Lanjut');
      await acceptAndSave(tester);

      expect(pumped.session.profile, isNull);
      expect(pumped.request.loggedIn, isFalse);
      expect(
        find.text('Sesi kamu berakhir. Silakan masuk kembali.'),
        findsOneWidget,
      );
    });

    testWidgets('a network failure keeps the form', (tester) async {
      final pumped = await saveWith(
        tester,
        const ApiException(kNetworkErrorMessage),
      );

      expect(find.text(kNetworkErrorMessage), findsOneWidget);
      expect(pumped.session.isLoggedIn, isTrue);
      final save = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Mulai pakai Pinjemin'),
      );
      expect(save.onPressed, isNotNull);
    });
  });

  group('going back', () {
    testWidgets('back on later steps returns one step', (tester) async {
      await pumpOnboarding(tester);
      await toModeStep(tester);

      await systemBack(tester);
      expect(find.text('Lengkapi profil kamu'), findsOneWidget);
      expect(textOf(tester, phoneField), '08123456789');

      await tapText(tester, 'Kembali');
      expect(find.text('Halo, Roisul.'), findsOneWidget);

      await tapText(tester, 'Lanjut');
      await tapText(tester, 'Lanjut');
      await tapText(tester, 'Kembali');
      expect(find.text('Lengkapi profil kamu'), findsOneWidget);
    });

    testWidgets('back on the welcome step asks before signing out', (
      tester,
    ) async {
      final pumped = await pumpOnboarding(tester);

      await systemBack(tester);
      expect(find.text('Keluar dari akun?'), findsOneWidget);
      expect(
        find.text(
          'Profil kamu belum tersimpan. Kamu bisa melengkapinya lagi setelah masuk.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Batal');
      expect(find.text('Keluar dari akun?'), findsNothing);
      expect(pumped.session.isLoggedIn, isTrue);

      final posted = <String>[];
      await http.runWithClient(
        () async {
          await systemBack(tester);
          await tapText(tester, 'Keluar');
        },
        () => MockClient((outgoing) async {
          posted.add(outgoing.url.path);
          return http.Response('', 302);
        }),
      );

      expect(posted, ['/akun/logout/']);
      expect(pumped.session.isLoggedIn, isFalse);
      expect(pumped.request.loggedIn, isFalse);
    });

    testWidgets('a failed sign-out keeps the user here', (tester) async {
      final pumped = await pumpOnboarding(tester);

      await http.runWithClient(() async {
        await systemBack(tester);
        await tapText(tester, 'Keluar');
      }, () => MockClient((_) async => http.Response('Server error', 500)));

      expect(find.text('Gagal keluar. Coba lagi.'), findsOneWidget);
      expect(pumped.session.isLoggedIn, isTrue);
      expect(find.text('Halo, Roisul.'), findsOneWidget);
    });
  });

  group('motion and size', () {
    double opacityOf(WidgetTester tester, String text) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text(text),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    testWidgets('a new step fades in', (tester) async {
      await pumpOnboarding(tester);
      await tester.tap(find.text('Lanjut'));
      await tester.pump();

      expect(opacityOf(tester, 'Lengkapi profil kamu'), lessThan(1));
      await tester.pumpAndSettle();
      expect(opacityOf(tester, 'Lengkapi profil kamu'), 1);
    });

    testWidgets('steps switch at once when animations are off', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpOnboarding(tester);

      await tester.tap(find.text('Lanjut'));
      await tester.pump();

      expect(opacityOf(tester, 'Lengkapi profil kamu'), 1);
    });

    testWidgets('every step fits a small phone with large text', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      tester.view.physicalSize = const Size(640, 1136);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      expect(find.text('Lanjut').hitTestable(), findsOneWidget);
      await toModeStep(tester);
      expect(find.text('Mulai pakai Pinjemin').hitTestable(), findsOneWidget);
      // On a phone this small the consent is below the fold
      await tester.ensureVisible(find.textContaining('Saya menyetujui'));
      await tester.pumpAndSettle();
      await tester.tapOnText(
        find.textRange.ofSubstring('Kebijakan Privasi dan Ketentuan Pinjemin'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tutup').hitTestable(), findsOneWidget);
    });
  });
}
