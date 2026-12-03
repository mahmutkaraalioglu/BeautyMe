import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cosmetic_xai/main.dart';
import 'package:cosmetic_xai/services/ocr_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'DashboardScreen renders Hub sections in EN/TR and navigates to simplified InputScreen with Clear button',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CosmeticXaiApp(skipSplashInit: true));

    // Hub Dashboard renders in English by default
    expect(find.text('CosmeticXAI'), findsOneWidget);
    expect(find.text('Scan Barcode'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Analyze without barcode'), findsOneWidget);
    expect(find.text('For me'), findsOneWidget);
    expect(find.text('Sign In / Register'), findsOneWidget);
    expect(find.text('Skin Profile & Allergens'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Switch to Turkish
    await tester.tap(find.text('TR'));
    await tester.pumpAndSettle();
    expect(find.text('Barkod tarayın'), findsOneWidget);
    expect(find.text('Araştır'), findsOneWidget);
    expect(find.text('Barkod olmadan analiz et'), findsOneWidget);
    expect(find.text('Benim için'), findsOneWidget);
    expect(find.text('Giriş / Kayıt'), findsOneWidget);
    expect(find.text('Favoriler'), findsOneWidget);
    expect(find.text('Geçmiş'), findsOneWidget);
    expect(find.text('Ayarlar'), findsOneWidget);

    // Switch back to EN & open Analyze without barcode -> simplified InputScreen
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyze without barcode'));
    await tester.pumpAndSettle();

    expect(find.text('Run Personalized XAI Analysis'), findsOneWidget);
    expect(find.text('Scan Label (Camera)'), findsOneWidget);
    expect(find.text('From Gallery'), findsOneWidget);
    expect(find.text('Scan Barcode (Exact)'), findsNothing);
    expect(find.text('0 / 200'), findsOneWidget);

    // Type 5 ingredients directly into the INCI box
    await tester.enterText(
      find.byType(TextField),
      'Aqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum',
    );
    await tester.pumpAndSettle();
    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('5 / 200'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Clear'), findsNothing);
    expect(find.text('0 / 200'), findsOneWidget);
  });

  test('OcrService.cleanIngredientText extracts and normalizes INCI labels',
      () {
    const raw =
        'SUPER MOISTURIZING CREAM 50ML\nINGREDIENTS: Aqua, Gly-\ncerin, Methylparaben • Sodium\nHyaluronate, Parfum.';
    final cleaned = OcrService.cleanIngredientText(raw);
    expect(
      cleaned,
      'Aqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum',
    );

    const trRaw = 'İÇİNDEKİLER: Aqua, Niacinamide, Panthenol.';
    expect(
      OcrService.cleanIngredientText(trRaw),
      'Aqua, Niacinamide, Panthenol',
    );
  });
}
