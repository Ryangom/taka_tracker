import 'package:flutter/material.dart';

/// Curated catalog of category icons and colors. Maps a stable string
/// [iconKey] to a Material [IconData] and a tint color so custom categories
/// render consistently across Activity, Budget, Quick Add and Reports.
class CategoryIconCatalog {
  const CategoryIconCatalog._();

  static const Map<String, IconData> icons = {
    'food': Icons.restaurant_rounded,
    'grocery': Icons.local_grocery_store_rounded,
    'transport': Icons.directions_car_rounded,
    'rickshaw': Icons.electric_rickshaw_rounded,
    'fuel': Icons.local_gas_station_rounded,
    'home': Icons.home_rounded,
    'rent': Icons.apartment_rounded,
    'utilities': Icons.bolt_rounded,
    'mobile': Icons.smartphone_rounded,
    'internet': Icons.wifi_rounded,
    'health': Icons.medical_services_rounded,
    'pharmacy': Icons.local_pharmacy_rounded,
    'education': Icons.school_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'entertainment': Icons.movie_rounded,
    'family': Icons.family_restroom_rounded,
    'gift': Icons.card_giftcard_rounded,
    'bills': Icons.receipt_long_rounded,
    'emi': Icons.credit_card_rounded,
    'savings': Icons.savings_rounded,
    'salary': Icons.payments_rounded,
    'business': Icons.business_center_rounded,
    'freelance': Icons.laptop_rounded,
    'transfer': Icons.swap_horiz_rounded,
    'other': Icons.category_rounded,
  };

  static const List<Color> colors = [
    Color(0xFF1E8E5A), // green
    Color(0xFF0F8B8D), // teal
    Color(0xFF12263F), // navy
    Color(0xFFC0392B), // red
    Color(0xFFD98E04), // amber
    Color(0xFF8E44AD), // purple
    Color(0xFF2C7A7B), // deep teal
    Color(0xFFB9770E), // dark amber
  ];

  static IconData iconFor(String? key) =>
      icons[key] ?? Icons.category_rounded;

  static Color colorFor(int? colorValue) {
    if (colorValue == null) return colors.first;
    return Color(colorValue);
  }

  /// Picks a deterministic color for a system category name when no explicit
  /// color is stored.
  static Color colorForName(String name) {
    final hash = name.codeUnits.fold(0, (a, b) => a + b);
    return colors[hash % colors.length];
  }

  static String keyForName(String name) {
    final n = name.toLowerCase();
    if (n.contains('food') || n.contains('grocery')) return 'food';
    if (n.contains('transport')) return 'transport';
    if (n.contains('rent') || n.contains('utilities')) return 'rent';
    if (n.contains('mobile') || n.contains('internet')) return 'mobile';
    if (n.contains('health')) return 'health';
    if (n.contains('education')) return 'education';
    if (n.contains('shopping')) return 'shopping';
    if (n.contains('entertain') || n.contains('fun')) return 'entertainment';
    if (n.contains('family') || n.contains('gift')) return 'family';
    if (n.contains('bill') || n.contains('fee')) return 'bills';
    if (n.contains('emi') || n.contains('loan')) return 'emi';
    if (n.contains('credit card')) return 'emi';
    if (n.contains('saving')) return 'savings';
    if (n.contains('salary')) return 'salary';
    if (n.contains('business')) return 'business';
    if (n.contains('freelance')) return 'freelance';
    if (n.contains('transfer')) return 'transfer';
    return 'other';
  }
}

/// A tinted circular avatar showing a category icon.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    super.key,
    required this.iconKey,
    required this.colorValue,
    this.size = 40,
  });

  final String iconKey;
  final int colorValue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = CategoryIconCatalog.colorFor(colorValue);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(
        CategoryIconCatalog.iconFor(iconKey),
        color: color,
        size: size * 0.5,
      ),
    );
  }
}