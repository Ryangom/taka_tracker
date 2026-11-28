import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/app/theme.dart';

/// Phase 1 golden scaffold: verifies the theme renders the expected
/// Material 3 palette tokens. A full Dashboard golden test lands in
/// Phase 2 once the dashboard widgets are implemented.
void main() {
  testWidgets('light theme uses navy primary + teal secondary', (tester) async {
    final theme = lightTheme();
    expect(theme.colorScheme.primary, const Color(0xFF12263F));
    expect(theme.colorScheme.secondary, const Color(0xFF0F8B8D));
  });

  testWidgets('dark theme has dark surfaces', (tester) async {
    final theme = darkTheme();
    expect(theme.colorScheme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF0A1320));
  });

  testWidgets('golden: simple palette swatch grid', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme(),
        home: const _PaletteSwatch(),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(_PaletteSwatch),
      matchesGoldenFile('golden/palette_swatch.png'),
    );
  });
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch();

  @override
  Widget build(BuildContext context) {
    const swatches = <(String, Color)>[
      ('Navy', Color(0xFF12263F)),
      ('Teal', Color(0xFF0F8B8D)),
      ('Green', Color(0xFF1E8E5A)),
      ('Red', Color(0xFFC0392B)),
      ('Amber', Color(0xFFD98E04)),
      ('Light Grey', Color(0xFFF4F6F8)),
      ('Mint', Color(0xFFE6F4F1)),
    ];
    return Material(
      child: SizedBox(
        width: 320,
        height: 240,
        child: GridView.count(
          crossAxisCount: 4,
          children: swatches
              .map((s) => ColoredBox(
                    color: s.$2,
                    child: Center(
                      child: Text(
                        s.$1,
                        style: TextStyle(
                          color: s.$2.computeLuminance() < 0.5
                              ? Colors.white
                              : Colors.black,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),)
              .toList(),
        ),
      ),
    );
  }
}
