import 'package:flutter/material.dart';

import '../screens/barang/daftar_barang_page.dart';
import '../screens/barang/tambah_barang_page.dart';
import '../screens/help_center_screen.dart';
import '../screens/kategori/browse_page.dart';
import '../screens/lokasi/saved_locations_page.dart';
import '../screens/profile_screen.dart';
import '../screens/transaksi/daftar_transaksi_page.dart';

class AppRoutes {
  static const browse = '/browse';
  static const myItems = '/barang-saya';
  static const addItem = '/tambah-barang';
  static const savedLocations = '/lokasi-saya';
  static const transactions = '/transaksi';
  static const profile = '/profil';
  static const help = '/bantuan';
}

/// Smooth slide + fade transition applied across all platforms via
/// [PageTransitionsTheme], as well as named routes in [AppRouter].
class PinjeminPageTransitionsBuilder extends PageTransitionsBuilder {
  const PinjeminPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.05, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

class AppRouter {
  static PageRoute<T> smoothRoute<T>(Widget page, {RouteSettings? settings}) {
    return PageRouteBuilder<T>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          const PinjeminPageTransitionsBuilder().buildTransitions(
            ModalRoute.of(context) as PageRoute<T>,
            context,
            animation,
            secondaryAnimation,
            child,
          ),
    );
  }

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final page = switch (settings.name) {
      AppRoutes.browse => const BrowsePage(),
      AppRoutes.myItems => const DaftarBarangPage(),
      AppRoutes.addItem => const TambahBarangPage(),
      AppRoutes.savedLocations => const SavedLocationsPage(),
      AppRoutes.transactions => const DaftarTransaksiPage(),
      AppRoutes.profile => const ProfileScreen(),
      AppRoutes.help => const HelpCenterScreen(),
      _ => null,
    };
    if (page == null) return null;
    return MaterialPageRoute<dynamic>(builder: (_) => page, settings: settings);
  }
}
