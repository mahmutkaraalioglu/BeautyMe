import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

enum AppLanguage { en, tr }

class LanguageProvider extends ChangeNotifier {
  AppLanguage _language = AppLanguage.en;

  AppLanguage get language => _language;
  bool get isTurkish => _language == AppLanguage.tr;

  void setLanguage(AppLanguage lang) {
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
  }

  void toggle() {
    _language = _language == AppLanguage.en ? AppLanguage.tr : AppLanguage.en;
    notifyListeners();
  }
}

/// Compact EN | TR segmented toggle placed in AppBar actions.
class LanguageToggleButton extends StatelessWidget {
  const LanguageToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final langProvider = context.watch<LanguageProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Container(
        height: 34,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LangChip(
              label: 'EN',
              selected: !langProvider.isTurkish,
              onTap: () => langProvider.setLanguage(AppLanguage.en),
            ),
            _LangChip(
              label: 'TR',
              selected: langProvider.isTurkish,
              onTap: () => langProvider.setLanguage(AppLanguage.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class _LangChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LangChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.bold,
              ),
        ),
      ),
    );
  }
}

class AppStrings {
  final bool tr;

  const AppStrings(this.tr);

  static AppStrings of(BuildContext context) {
    final isTr = context.watch<LanguageProvider>().isTurkish;
    return AppStrings(isTr);
  }

  static AppStrings read(BuildContext context) {
    final isTr = context.read<LanguageProvider>().isTurkish;
    return AppStrings(isTr);
  }

  // Disclaimer
  String get defaultDisclaimer => tr
      ? 'Tahminler yalnızca bilgilendirme amaçlı in vitro Tox21 hücresel test verilerine dayanır. Formülasyon ve konsantrasyon etkilerini içermez; tıbbi veya düzenleyici onay yerine geçmez.'
      : 'Predictions are derived from in vitro Tox21 cellular assays for informational screening only. They do not account for concentration or formulation and do not replace medical or regulatory advice.';

  // Auth Screen
  String get loginTab => tr ? 'Giriş Yap' : 'Sign In';
  String get registerTab => tr ? 'Kayıt Ol' : 'Create Account';
  String get identifierLabel =>
      tr ? 'Kullanıcı Adı veya E-posta' : 'Username or Email';
  String get usernameLabel => tr ? 'Kullanıcı Adı' : 'Username';
  String get emailOptionalLabel =>
      tr ? 'E-posta Adresi (İsteğe Bağlı)' : 'Email Address (Optional)';
  String get fullNameLabel => tr ? 'Ad Soyad' : 'Full Name';
  String get passwordLabel => tr ? 'Şifre' : 'Password';
  String get pwRuleLength => tr ? 'En az 8 karakter' : 'At least 8 characters';
  String get pwRuleUpper =>
      tr ? 'En az 1 büyük harf (A-Z)' : 'At least 1 uppercase letter (A-Z)';
  String get pwRuleLower =>
      tr ? 'En az 1 küçük harf (a-z)' : 'At least 1 lowercase letter (a-z)';
  String get pwRuleDigit =>
      tr ? 'En az 1 rakam (0-9)' : 'At least 1 number (0-9)';
  String get pwRuleSpecial => tr
      ? 'En az 1 özel karakter (!@#._-)'
      : 'At least 1 special character (!@#._-)';
  String get pwPolicyError => tr
      ? 'Lütfen tüm şifre güvenliği kurallarını tamamlayın.'
      : 'Please satisfy all password security rules.';
  String get showPasswordTooltip =>
      tr ? 'Şifreyi göster / gizle' : 'Show / hide password';
  String get signInButton => tr ? 'Giriş Yap' : 'Sign In';
  String get signUpButton => tr ? 'Hesap Oluştur ve Başla' : 'Create Account';
  String get demoSignInButton =>
      tr ? 'Demo Hesapla Deneyin (Zeynep)' : 'Try Demo Account (Zeynep)';
  String get guestButton =>
      tr ? 'Misafir Olarak Devam Et' : 'Continue as Guest';
  String get authHeadline => tr
      ? 'Cilt Profilinize Özel Kozmetik Güvenlik Asistanı'
      : 'Personalized Explainable Cosmetic Safety Screening';
  String get authSubheadline => tr
      ? 'Alerjilerinizi ve cilt hassasiyetlerinizi kaydedin; her analiz size özel yapılsın.'
      : 'Save your allergies and skin profile so every ingredient scan adapts to you.';
  String get logoutButton => tr ? 'Çıkış Yap' : 'Sign Out';
  String get signInRequiredBanner => tr
      ? 'Misafir modundasınız — taramalarınızı kalıcı kaydetmek için giriş yapın.'
      : 'Guest mode — sign in to save scan history permanently across sessions.';

  // Bottom Navigation Tabs & Hub Dashboard
  String get navScan => tr ? 'Tara' : 'Scan';
  String get navCatalog => tr ? 'Araştır' : 'Explore';
  String get navCompare => tr ? 'Karşılaştır' : 'Compare';
  String get navFavorites => tr ? 'Favoriler' : 'Favorites';
  String get navProfile => tr ? 'Profil' : 'Profile';

  // Hub Dashboard (Home)
  String get hubScanBarcode => tr ? 'Barkod tarayın' : 'Scan Barcode';
  String get hubExplore => tr ? 'Araştır' : 'Explore';
  String get hubAnalyzeWithoutBarcode =>
      tr ? 'Barkod olmadan analiz et' : 'Analyze without barcode';
  String get hubForMe => tr ? 'Benim için' : 'For me';
  String get hubAuthTitle => tr ? 'Giriş / Kayıt' : 'Sign In / Register';
  String get hubAuthSubtitle => tr
      ? 'Kişisel profil ve geçmiş için oturum açın'
      : 'Sign in to sync your profile & history';
  String get hubProfileCardTitle =>
      tr ? 'Cilt Profili & Alerjenlerim' : 'Skin Profile & Allergens';
  String get hubProfileCardSubtitle => tr
      ? 'Alerjenlerinizi ve cilt hassasiyetlerinizi yönetin'
      : 'Personalize alerts for your skin & allergies';
  String get hubFavoritesTitle => tr ? 'Favoriler' : 'Favorites';
  String get hubFavoritesSubtitle =>
      tr ? 'Bir ürünü kolayca bulun' : 'Find your saved products easily';
  String get hubHistoryTitle => tr ? 'Geçmiş' : 'History';
  String get hubHistorySubtitle =>
      tr ? 'Görüntülenen ve analiz edilen ürünleriniz' : 'Your analyzed products';
  String get hubSettingsTitle => tr ? 'Ayarlar' : 'Settings';
  String get hubSettingsSubtitle =>
      tr ? 'Tema, dil, güvenlik ve rehber...' : 'Theme, language, security & FAQ...';

  // Settings Screen
  String get settingsLanguageTitle => tr ? 'Uygulama Dili' : 'App Language';
  String get settingsThemeTitle => tr ? 'Tema / Görünüm' : 'Appearance / Theme';
  String get themeLightLabel => tr ? 'Aydınlık' : 'Light';
  String get themeDarkLabel => tr ? 'Karanlık' : 'Dark';
  String get settingsSecuritySection =>
      tr ? 'Hesap Güvenliği & Veri Yönetimi' : 'Account Security & Data';
  String get changePasswordTitle => tr ? 'Şifre Değiştir' : 'Change Password';
  String get currentPasswordLabel => tr ? 'Mevcut Şifre' : 'Current Password';
  String get newPasswordLabel => tr ? 'Yeni Şifre' : 'New Password';
  String get passwordChangedMsg =>
      tr ? 'Şifreniz başarıyla güncellendi.' : 'Your password has been updated.';
  String get clearHistoryTitle =>
      tr ? 'Tarama Geçmişini Temizle' : 'Clear Scan History';
  String get clearHistoryConfirm => tr
      ? 'Kaydedilmiş tüm ürün tarama geçmişiniz silinecek. Devam etmek istiyor musunuz?'
      : 'All saved product scan history will be permanently deleted. Continue?';
  String get historyClearedMsg =>
      tr ? 'Tarama geçmişi temizlendi.' : 'Scan history cleared.';
  String get deleteAccountTitle =>
      tr ? 'Hesabı Kalıcı Sil' : 'Delete Account Permanently';
  String get deleteAccountConfirm => tr
      ? 'Hesabınız, cilt profiliniz, favorileriniz ve tüm taramalarınız kalıcı olarak silinecektir. Bu işlem geri alınamaz.'
      : 'Your account, skin profile, favorites, and scan history will be permanently deleted. This cannot be undone.';
  String get deleteAccountConfirmBtn => tr ? 'Hesabı Sil' : 'Delete Account';
  String get accountDeletedMsg =>
      tr ? 'Hesabınız kalıcı olarak silindi.' : 'Your account has been deleted.';
  String get settingsFaqTitle =>
      tr ? 'Sık Sorulan Sorular & Rehber' : 'FAQ & Scientific Guide';

  List<Map<String, String>> get faqItems => tr
      ? const [
          {
            'q': 'SHAP değeri ve grafikler ne anlama gelir?',
            'a':
                'SHAP (SHapley Additive exPlanations), makine öğrenmesi modelinin bir bileşen için neden yüksek veya düşük biyolojik aktivite sinyali verdiğini gösterir. Sağa (pembe/kırmızı) uzanan çubuklar risk sinyalini artıran, sola (yeşil) uzanan çubuklar ise azaltan kimyasal alt yapıları ifade eder.',
          },
          {
            'q': 'Uygulama Alanı (Kapsam İçi / Kapsam Dışı) nedir?',
            'a':
                'Modelin tahmin güvenilirliği, bileşenin Tox21 eğitim veri setindeki moleküllere olan Tanimoto yapısal benzerliği ile ölçülür. Benzerlik 0.30 altındaysa bileşen "Kapsam Dışı (Düşük Güven)" olarak işaretlenir ve tahminin temkinli yorumlanması önerilir.',
          },
          {
            'q': 'Polimer, Karışım veya İnorganik maddeler neden analiz edilmez?',
            'a':
                'Tox21 makine öğrenmesi modelleri belirli bir 2B moleküler yapıya (SMILES) sahip organik kimyasallar üzerinde eğitilmiştir. Doğal bitki özütleri, parfüm karışımları, polimerler ve inorganik mineraller tek bir SMILES ile temsil edilemediği için kapsam dışı bırakılır; ancak AB CosIng işlev bilgileri ve kişisel alerji kontrolleri yine de uygulanır.',
          },
          {
            'q': 'Kişisel Cilt Uyumu skoru nasıl hesaplanır?',
            'a':
                'Cilt Profili formunda belirttiğiniz alerjenler, kaçınmak istediğiniz bileşen grupları (Paraben, Parfüm, Sülfat vb.), cilt tipiniz ve hamilelik/hormonal hassasiyet seçimleriniz ürünün INCI listesi ve Tox21 sinyalleriyle birleştirilerek 0–100 arası şeffaf bir uyum puanı üretilir.',
          },
          {
            'q': 'Bu sonuçlar tıbbi veya resmi güvenlik onayı yerine geçer mi?',
            'a':
                'Hayır. CosmeticXAI, in vitro Tox21 hücresel testlerine ve AB CosIng kayıtlarına dayalı bilgilendirici bir karar destek aracıdır. Ürün konsantrasyonunu veya klinik dermatolojik testleri ölçmez; tıbbi teşhis veya yasal onay yerine geçmez.',
          },
        ]
      : const [
          {
            'q': 'What do SHAP values and bar charts mean?',
            'a':
                'SHAP (SHapley Additive exPlanations) explains why the ML model predicted a higher or lower activity signal for a molecule. Bars extending right increase the predicted signal, while bars extending left reduce it.',
          },
          {
            'q': 'What is the Applicability Domain (In Domain / Out of Domain)?',
            'a':
                'Prediction reliability is bounded by maximum Tanimoto structural similarity to the Tox21 training compounds. Molecules below 0.30 similarity are flagged as Out of Domain (Low Confidence) so you know when to interpret predictions cautiously.',
          },
          {
            'q': 'Why are Polymers, Mixtures, or Inorganics unmapped?',
            'a':
                'Tox21 QSAR models require a discrete organic SMILES molecular structure. Botanical extracts, fragrance mixtures, polymers, and mineral pigments lack a single SMILES representation, though EU CosIng metadata and your personal allergen rules are still checked.',
          },
          {
            'q': 'How is the Personal Skin Compatibility score calculated?',
            'a':
                'Your declared allergens, free-from filters, skin type, and pregnancy/hormonal sensitivities are combined with EU CosIng roles and Tox21 pathway signals into a transparent 0–100 compatibility score.',
          },
          {
            'q': 'Do these results replace medical or regulatory advice?',
            'a':
                'No. CosmeticXAI is an informational decision-support tool based on in vitro Tox21 assays and EU CosIng records. It does not account for formulation concentration and does not constitute medical or regulatory approval.',
          },
        ];

  String get settingsAboutTitle =>
      tr ? 'CosmeticXAI Hakkında' : 'About CosmeticXAI';
  String get settingsAboutBody => tr
      ? 'CosmeticXAI, 12 Tox21 biyolojik aktivite yolağı için açıklanabilir makine öğrenmesi (SHAP), Tanimoto Uygulama Alanı (AD) güvenilirlik analizi ve AB CosIng veritabanını birleştiren bir karar destek uygulamasıdır.'
      : 'CosmeticXAI combines explainable ML (SHAP) across 12 Tox21 endpoints, Tanimoto Applicability Domain screening, and the EU CosIng database.';

  // Favorites Screen
  String get favoritesTitle => tr ? 'Favori Ürünlerim' : 'My Favorite Products';
  String get favoritesEmptyTitle =>
      tr ? 'Henüz favori ürününüz yok' : 'No favorite products yet';
  String get favoritesEmptyHint => tr
      ? 'Ürün Ara sekmesindeki ürünlerin yanındaki kalp (♡) ikonuna dokunarak favorilerinize ekleyebilirsiniz.'
      : 'Tap the heart (♡) icon on any product in Catalog to save it here.';
  String get favoriteTooltipAdd =>
      tr ? 'Favorilere ekle' : 'Add to favorites';
  String get favoriteTooltipRemove =>
      tr ? 'Favorilerden çıkar' : 'Remove from favorites';

  String categoryLabel(String key) {
    switch (key) {
      case 'all':
        return tr ? 'Tümü' : 'All';
      case 'sunscreen':
        return tr ? 'Güneş Kremi' : 'Sunscreen';
      case 'skincare':
        return tr ? 'Yüz & Krem' : 'Skincare';
      case 'cleanser':
        return tr ? 'Temizleyici' : 'Cleanser';
      case 'haircare':
        return tr ? 'Saç Bakımı' : 'Haircare';
      case 'makeup':
        return tr ? 'Makyaj' : 'Makeup';
      case 'body':
        return tr ? 'Vücut & El' : 'Body & Hand';
      case 'deodorant':
        return tr ? 'Deo & Parfüm' : 'Deo & Scent';
      default:
        return key;
    }
  }

  // Input Screen
  String get appSubtitle => tr
      ? 'Kişiselleştirilmiş XAI İçerik Analizi'
      : 'Personalized Explainable AI Scanner';
  String get scanHubTitle =>
      tr ? 'Hızlı Etiket Tarama' : 'Quick Label Scan';
  String get structureDiagramLabel =>
      tr ? '2B Moleküler Yapı (RDKit)' : '2D Molecular Structure (RDKit)';
  String get quickAddTitle => tr
      ? 'CosIng Veritabanından Hızlı Ekle'
      : 'Quick-Add from CosIng Database';
  String get searchHint => tr
      ? 'INCI adı ara (ör. paraben, niacinamide)...'
      : 'Search INCI name (e.g., paraben, niacinamide)...';
  String get samplePresetsTitle =>
      tr ? 'Örnek Ürün Şablonları' : 'Sample Product Presets';
  String get ingredientListTitle =>
      tr ? 'İçerik Listesi (INCI)' : 'Ingredient List (INCI)';
  String get clearListButton => tr ? 'Temizle' : 'Clear';
  String get ingredientInputHint => tr
      ? 'Virgül veya yeni satırla ayrılmış içerikleri yapıştırın:\nAqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum'
      : 'Paste comma or newline separated ingredients:\nAqua, Glycerin, Methylparaben, Sodium Hyaluronate, Parfum';
  String get analyzeButton =>
      tr ? 'Kişisel XAI Analizi Başlat' : 'Run Personalized XAI Analysis';
  String get analyzingButton => tr
      ? 'Kimyasal Yapılar ve SHAP Analiz Ediliyor...'
      : 'Analyzing Structures & SHAP...';
  String get scanBarcodeButton =>
      tr ? 'Barkod Tara (En Kesin)' : 'Scan Barcode (Exact)';
  String get barcodeScannerTitle =>
      tr ? 'Ürün Barkodunu Tara' : 'Scan Product Barcode';
  String get barcodeHint => tr
      ? 'Ürün barkodunu çerçevenin içine hizalayın'
      : 'Align the product barcode inside the frame';
  String get toggleFlashTooltip => tr ? 'Flaş' : 'Toggle Flash';
  String get backButton => tr ? 'Geri Dön' : 'Back';
  String get capturePhotoBtn => tr ? 'Fotoğraf Çek' : 'Capture';
  String get retakePhotoBtn => tr ? 'Yeniden Çek' : 'Retake';
  String get usePhotoBtn => tr ? 'Etiketi Oku' : 'Scan Label';
  String get cropPhotoBtn => tr ? 'Kırp' : 'Crop';
  String get chooseGalleryBtn => tr ? 'Galeriden Fotoğraf Seç' : 'Choose Photo from Gallery';
  String get galleryEmptyHint => tr
      ? 'İçindekiler etiketinin fotoğrafını seçin veya geri dönün.'
      : 'Select a photo of the ingredient label, or tap Back to return.';
  String get labelCameraHint => tr
      ? 'İçindekiler (INCI) listesini çerçeveye hizalayıp Fotoğraf Çek\'e basın'
      : 'Align the Ingredients (INCI) list inside the frame and tap Capture';
  String get lookingUpBarcode =>
      tr ? 'Barkod sorgulanıyor...' : 'Looking up barcode...';
  String barcodeFound(String productName, int matched, int total) => tr
      ? '$productName bulundu! ($matched / $total içerik yüklendi)'
      : 'Found $productName! ($matched / $total ingredients loaded)';
  String barcodeNotFound(String code) => tr
      ? 'Barkod ($code) henüz kayıtlı değil. Şimdi "Etiketi Tara (Kamera)" ile içindekileri okutursan bu barkoda otomatik kaydedilecek!'
      : 'Barcode ($code) not registered yet. Scan the label with Camera now and it will be saved to this barcode automatically!';
  String barcodeAutoSaved(String code, int matched, int total) => tr
      ? 'Etiket okundu ($matched/$total içerik) ve $code barkoduna kaydedildi!'
      : 'Label scanned ($matched/$total matched) & saved to barcode $code!';
  String get cropTitle =>
      tr ? 'Sadece İçindekiler Kısmını Kırp' : 'Crop Ingredients Area';
  String get scanCameraButton =>
      tr ? 'Etiketi Tara (Kamera)' : 'Scan Label (Camera)';
  String get scanGalleryButton =>
      tr ? 'Galeriden Seç' : 'From Gallery';
  String get scanningLabel =>
      tr ? 'Etiket okunuyor (OCR)...' : 'Reading label (OCR)...';
  String get ocrNoTextFound => tr
      ? 'Fotoğrafta okunabilir içerik metni bulunamadı. Daha net ve yakın çekmeyi deneyin.'
      : 'No readable ingredient text was found. Try a closer, sharper photo.';
  String get ocrSuccess => tr
      ? 'Etiket okundu! Analiz etmeden önce listeyi kontrol edebilirsin.'
      : 'Label scanned! Review the ingredients before analyzing.';
  String ocrCorrectedSummary(int matched, int total) => tr
      ? 'Etiket okundu ve düzeltildi: $matched / $total içerik CosIng ile eşleştirildi!'
      : 'Label scanned & auto-corrected: $matched / $total ingredients matched!';
  String ocrFailed(String err) => tr
      ? 'Kamera/OCR hatası: $err'
      : 'Camera/OCR error: $err';
  String get emptyListError => tr
      ? 'Lütfen en az bir kozmetik içeriği girin.'
      : 'Please enter at least one cosmetic ingredient.';
  String maxIngredientsError(int count, int max) => tr
      ? 'Çok fazla içerik ($count). En fazla $max içerik girebilirsiniz.'
      : 'Too many ingredients ($count). Maximum allowed is $max.';
  String get analysisFailedTitle => tr ? 'Analiz Başarısız' : 'Analysis Failed';
  String get cancel => tr ? 'İptal' : 'Cancel';
  String get retry => tr ? 'Tekrar Dene' : 'Retry';

  String presetLabel(String key) {
    if (!tr) return key;
    switch (key) {
      case 'Demo (API Spec)':
        return 'Demo (Örnek Liste)';
      case 'Sample Moisturizer':
        return 'Örnek Nemlendirici';
      case 'Sample Sunscreen':
        return 'Örnek Güneş Kremi';
      default:
        return key;
    }
  }

  // Catalog Search Screen
  String get catalogTitle =>
      tr ? 'Ürün Kataloğu & Keşfet' : 'Product Gallery & Search';
  String get catalogHint => tr
      ? 'Marka veya ürün adı ara (Nivea, CeraVe, Bioderma)...'
      : 'Search brand or product (Nivea, CeraVe, Bioderma)...';
  String get catalogEmpty => tr
      ? 'Aramanızla eşleşen içerikli ürün bulunamadı.'
      : 'No products with ingredient lists matched your query.';
  String get catalogAnalyzeAction => tr ? 'Analiz Et' : 'Analyze';
  String get catalogLoadMore => tr ? 'Daha Fazla Yükle' : 'Load More';
  String get catalogComparePickSecond =>
      tr ? '2. ürünü + ile seçin' : 'Tap + on 2nd product';
  String catalogTotalProducts(int count) =>
      tr ? '$count ürün listeleniyor' : '$count products available';
  String get catalogAddCompareTooltip =>
      tr ? 'Karşılaştırmaya ekle' : 'Add to compare';
  String ingredientsCountBadge(int count) =>
      tr ? '$count bileşen' : '$count ing.';

  // Comparison Screen
  String get compareTitle =>
      tr ? 'Yan Yana Ürün Karşılaştırma' : 'Side-by-Side Comparison';
  String get compareSubtitle => tr
      ? 'İki formülü kişisel cilt profilinize ve Tox21 biyolojik yolaklarına göre kıyaslayın.'
      : 'Compare two formulations by personal skin fit and Tox21 pathway signals.';
  String get compareProductALabel => tr ? 'Ürün A' : 'Product A';
  String get compareProductBLabel => tr ? 'Ürün B' : 'Product B';
  String get compareButton => tr ? 'İki Ürünü Karşılaştır' : 'Compare Products';
  String get comparingButton =>
      tr ? 'Karşılaştırma Hesaplanıyor...' : 'Comparing Formulations...';
  String get comparePickWinner =>
      tr ? 'Profiliniz İçin Önerilen Tercih' : 'Best Fit for Your Profile';
  String get comparePickTie => tr ? 'Eşit Uyum' : 'Even Match';
  String get compareLoadCurrent =>
      tr ? 'Son Tarama / Editör' : 'Use Editor Text';
  String get comparePickCatalog => tr ? 'Katalogdan Seç' : 'Pick from Catalog';
  String get compareShared =>
      tr ? 'Ortak İçerikler' : 'Shared Ingredients';
  String compareOnlyIn(String productName) =>
      tr ? 'Yalnızca $productName içinde' : 'Only in $productName';
  String get compareMetricFit =>
      tr ? 'Kişisel Cilt Uyumu' : 'Personal Skin Fit';
  String get compareMetricAllergy =>
      tr ? 'Alerjen / Tercih Çakışması' : 'Allergy / Avoid Hits';
  String get compareMetricHighRisk =>
      tr ? 'Yüksek Sinyalli Bileşen' : 'High Tox21 Signals';
  String get compareMetricNrPeak =>
      tr ? 'En Yüksek Hormonal (NR) Yolak' : 'Peak Hormonal (NR) Signal';
  String get compareMetricSrPeak =>
      tr ? 'En Yüksek Hücresel Stres (SR)' : 'Peak Stress (SR) Signal';
  String get compareMetricDomain =>
      tr ? 'Tox21 Güvenilir Kapsam' : 'In Applicability Domain';

  // Personal Profile & Wardrobe
  String get profileSubTabForm => tr ? 'Cilt & Alerji Formu' : 'Skin & Allergies';
  String get profileSubTabWardrobe => tr ? 'Dolabım & Geçmiş' : 'Wardrobe & History';
  String get skinTypeSection => tr ? 'Cilt Tipiniz' : 'Your Skin Type';
  String get ageGroupLabel => tr ? 'Yaş Aralığı' : 'Age Group';
  String get skinConcernsSection =>
      tr ? 'Cilt Durumu ve Özel Hassasiyetler' : 'Skin Conditions & Sensitivities';
  String get avoidGroupsSection =>
      tr ? 'Kaçınmak İstediğiniz Gruplar (Free-From)' : 'Ingredients to Avoid (Free-From)';
  String get allergiesSection =>
      tr ? 'Kişisel Alerjenleriniz (Bileşen Bazlı)' : 'Your Personal Allergens';
  String get allergenInputHint => tr
      ? 'Alerjiniz olan maddeyi arayın veya ekleyin (ör. Limonene, Linalool)...'
      : 'Search or add an allergen ingredient (e.g., Limonene, Linalool)...';
  String get addAllergenButton => tr ? 'Ekle' : 'Add';
  String get quickAllergensLabel =>
      tr ? 'Yaygın Kozmetik Alerjenleri:' : 'Common Allergens:';
  String get notesLabel => tr ? 'Ek Notlar' : 'Personal Notes';
  String get saveProfileButton =>
      tr ? 'Profilimi Kaydet' : 'Save My Profile';
  String get profileSavedMsg => tr
      ? 'Kişisel profiliniz kaydedildi! Bundan sonraki analizler buna göre değerlendirilecek.'
      : 'Profile saved! Future analyses will personalize alerts for you.';
  String get favoritesOnlyFilter =>
      tr ? 'Sadece Favoriler (Dolabım)' : 'Favorites Only (Wardrobe)';
  String get historyEmpty => tr
      ? 'Henüz kaydedilmiş ürün taramanız yok.'
      : 'No saved product scans yet.';

  String skinTypeLabel(String key) {
    switch (key) {
      case 'normal':
        return tr ? 'Normal' : 'Normal';
      case 'dry':
        return tr ? 'Kuru' : 'Dry';
      case 'oily':
        return tr ? 'Yağlı' : 'Oily';
      case 'combination':
        return tr ? 'Karma' : 'Combination';
      case 'sensitive':
        return tr ? 'Hassas' : 'Sensitive';
      case 'atopic':
        return tr ? 'Atopik / Egzamaya Yatkın' : 'Atopic / Barrier-Prone';
      default:
        return key;
    }
  }

  String skinConcernLabel(String key) {
    switch (key) {
      case 'acne_prone':
        return tr ? 'Akneye Meyilli' : 'Acne-Prone';
      case 'rosacea_redness':
        return tr ? 'Kızarıklık / Rosacea' : 'Redness / Rosacea';
      case 'eczema_barrier':
        return tr ? 'Bariyer Hassasiyeti' : 'Weak Barrier / Eczema';
      case 'hyperpigmentation':
        return tr ? 'Leke Hassasiyeti' : 'Hyperpigmentation';
      case 'pregnancy_nursing':
        return tr ? 'Hamilelik / Emzirme Dönemi' : 'Pregnancy / Nursing';
      default:
        return key;
    }
  }

  String avoidGroupLabel(String key) {
    switch (key) {
      case 'parabens':
        return tr ? 'Paraben İçermesin' : 'Paraben-Free';
      case 'fragrance':
        return tr ? 'Parfüm / Esans İçermesin' : 'Fragrance-Free';
      case 'sulfates':
        return tr ? 'Sülfat (SLS/SLES) İçermesin' : 'Sulfate-Free';
      case 'drying_alcohols':
        return tr ? 'Kurutucu Alkol İçermesin' : 'Drying Alcohol-Free';
      case 'silicones':
        return tr ? 'Silikon İçermesin' : 'Silicone-Free';
      case 'chemical_uv':
        return tr ? 'Kimyasal UV Filtresi İçermesin' : 'Chemical UV-Free';
      case 'formaldehyde_releasers':
        return tr
            ? 'Formaldehit Salınımlı Koruyucu İçermesin'
            : 'Formaldehyde-Donor Free';
      default:
        return key;
    }
  }

  // Results Summary & Infographics
  String get summaryTitle => tr ? 'Kişisel Risk Özeti' : 'Personalized Summary';
  String get noResults => tr
      ? 'Gösterilecek analiz sonucu bulunamadı.'
      : 'No analysis results available.';
  String get statParsed => tr ? 'Okunan' : 'Parsed';
  String get statAnalyzed => tr ? 'ML Analizi' : 'ML Analyzed';
  String get statUnmapped => tr ? 'Kapsam Dışı' : 'Unmapped';
  String get filterAll => tr ? 'Tümü' : 'All';
  String get filterAlerts => tr ? 'Uyarılarım' : 'My Alerts';
  String get filterAnalyzed => tr ? 'ML Analizi' : 'Analyzed';
  String get filterUnmapped => tr ? 'Kapsam Dışı' : 'Unmapped';
  String get topPathwayLabel => tr ? 'En Yüksek Yolak' : 'Top Pathway';
  String get shapDetailsLink => tr ? 'SHAP ve Detay' : 'SHAP & Details';
  String get ingredientDetailsLink => tr ? 'Detaylar' : 'Details';
  String get showTechnicalDetailsBtn => tr
      ? 'Teknik Grafikleri ve Ayrıntıları Göster'
      : 'Show Technical Charts & Details';
  String get hideTechnicalDetailsBtn =>
      tr ? 'Teknik Ayrıntıları Gizle' : 'Hide Technical Details';
  String get showShapDetailsBtn => tr
      ? 'SHAP Grafiklerini ve Bilimsel Analizi Göster'
      : 'Show SHAP Charts & Scientific Analysis';
  String get hideShapDetailsBtn => tr
      ? 'SHAP Grafiklerini ve Teknik Detayları Gizle'
      : 'Hide SHAP Charts & Technical Details';
  String get shapHiddenHint => tr
      ? '2B molekül yapısı, Tanimoto güven alanı ve 12 Tox21 yolağına ait SHAP grafiklerini görmek için butona dokunun.'
      : 'Tap above to inspect 2D molecular structure, Tanimoto domain, and SHAP charts across 12 Tox21 pathways.';
  String get overallSignalLabel =>
      tr ? 'Genel Biyolojik Aktivite Sinyali' : 'Overall Biological Activity Signal';
  String get technicalDetailsCardTitle =>
      tr ? 'Kimyasal Yapı ve Uygulama Alanı' : 'Molecular Structure & Domain';
  String get simpleSummaryAttention => tr ? 'Dikkat' : 'Attention';
  String get simpleSummaryModerate => tr ? 'Orta' : 'Moderate';
  String get simpleSummaryClean => tr ? 'Düşük Risk' : 'Low Risk';
  String get simpleRiskHigh => tr ? 'Dikkat' : 'High';
  String get simpleRiskModerate => tr ? 'Orta' : 'Moderate';
  String get simpleRiskLow => tr ? 'Düşük' : 'Low';
  String get simpleRiskInfo => tr ? 'Bilgi' : 'Info';
  String get ingredientsListHeader => tr ? 'İçindekiler' : 'Ingredients';
  String get tapIngredientForShapHint => tr
      ? 'Detay ve SHAP için satıra dokunun'
      : 'Tap any row for details & SHAP';
  String get scopeInfoLabel => tr ? 'Kapsam Notu' : 'Scope Note';
  String get showFormulationChartsBtn => tr
      ? 'Formülasyon ve 12 Yolak Grafiklerini Göster'
      : 'Show Formulation & 12-Pathway Charts';
  String get hideFormulationChartsBtn => tr
      ? 'Formülasyon Grafiklerini Gizle'
      : 'Hide Formulation Charts';
  String get cosingFunctionsLabel =>
      tr ? 'CosIng İşlevleri' : 'CosIng Functions';
  String get personalFitTitle =>
      tr ? 'Kişisel Cilt Uyumu Skoru' : 'Personal Skin Compatibility';
  String get editProfileLink => tr ? 'Profili Düzenle' : 'Edit Profile';
  String get formulationBreakdownTitle =>
      tr ? 'Formülasyon İşlev Dağılımı' : 'Formulation Role Breakdown';
  String get pathwayOverviewTitle => tr
      ? '12 Tox21 Yolak Özeti (Endokrin NR vs Stres SR)'
      : '12 Tox21 Pathway Overview (Endocrine NR vs Stress SR)';
  String get personalAlertsSection =>
      tr ? 'Profilinize Göre Tespit Edilen Uyarılar' : 'Personalized Profile Alerts';
  String get sendToCompareButton =>
      tr ? 'Karşılaştır' : 'Compare';

  String verdictTitle(String verdict) {
    switch (verdict) {
      case 'avoid':
        return tr ? 'Profilinizle Uyumsuz / Alerjen!' : 'Not Recommended for You';
      case 'caution':
        return tr ? 'Dikkatle Değerlendirin' : 'Review With Caution';
      default:
        return tr ? 'Profilinizle Uyumlu Görünüyor' : 'Good Match for Your Profile';
    }
  }

  String functionBucketLabel(String key) {
    if (!tr) return key;
    const map = {
      'UV Filter': 'UV Filtresi',
      'Preservative': 'Koruyucu',
      'Fragrance': 'Parfüm / Esans',
      'Humectant': 'Nem Tutucu',
      'Surfactant': 'Yüzey Aktif / Temizleyici',
      'Emollient': 'Yumuşatıcı / Bariyer',
      'Antioxidant / Active': 'Antioksidan / Aktif',
      'Solvent': 'Çözücü',
      'Other / Stabilizer': 'Diğer / Stabilizatör',
    };
    return map[key] ?? key;
  }

  String riskSignalBadge(double probability) {
    final pct = (probability * 100).toStringAsFixed(0);
    return tr ? 'Risk Sinyali: %$pct' : 'Risk Signal: $pct%';
  }

  String confidenceChipLabel(bool inDomain, double similarity) {
    final pct = (similarity * 100).toStringAsFixed(0);
    if (!inDomain) {
      return tr ? 'Kapsam Dışı • %$pct' : 'Out of Domain • $pct%';
    }
    return tr ? 'Kapsam İçi • %$pct' : 'In Domain • $pct%';
  }

  String signalLevel(String raw) {
    if (!tr) return raw;
    switch (raw) {
      case 'High Signal':
        return 'Yüksek Sinyal';
      case 'Moderate-High Signal':
        return 'Orta-Yüksek Sinyal';
      case 'Moderate Signal':
        return 'Orta Sinyal';
      case 'Low Signal':
        return 'Düşük Sinyal';
      default:
        return raw;
    }
  }

  String unmappedStatusLabel(String status) {
    switch (status) {
      case 'unmapped_polymer':
        return tr ? 'Polimer / Makromolekül' : 'Polymer / Macromolecule';
      case 'unmapped_mixture':
        return tr ? 'Karışım / Özüt' : 'Mixture / Extract';
      case 'unmapped_inorganic':
        return tr ? 'İnorganik Mineral' : 'Inorganic Mineral';
      case 'unmapped_no_structure':
        return tr ? 'SMILES Bulunamadı' : 'No SMILES';
      default:
        return tr ? 'Sözlükte Yok' : 'Not Found';
    }
  }

  String unmappedReason(String status, String? fallback) {
    if (!tr) return fallback ?? '';
    switch (status) {
      case 'unmapped_polymer':
        return 'Polimerik/makromoleküler yapı; tekil bir SMILES yapısı ile temsil edilemediği için model tahminine alınmadı.';
      case 'unmapped_mixture':
        return 'Karmaşık/tanımlanmamış karışım veya bitkisel özüt; ayrık molekül tahmini kapsamı dışındadır.';
      case 'unmapped_inorganic':
        return 'İnorganik mineral/pigment bileşiği; organik Tox21 model kapsamı dışındadır.';
      case 'unmapped_no_structure':
        return 'CosIng kaydı mevcut ancak yerel sözlükte çözümlenmiş SMILES yapısı bulunmuyor.';
      case 'unmapped_not_found':
        return 'İçerik adı yerel CosIng sözlüğünde bulunamadı.';
      default:
        return fallback ?? '';
    }
  }

  // Detail Screen
  String get metadataTitle => tr
      ? 'Kimyasal ve AB CosIng Bilgileri'
      : 'Chemical & EU CosIng Metadata';
  String get inciLabel => tr ? 'INCI Adı' : 'INCI Name';
  String get casLabel => tr ? 'CAS Numarası' : 'CAS Number';
  String get smilesLabel => tr ? 'Kanonik SMILES' : 'Canonical SMILES';
  String get functionsLabel => tr ? 'İşlevler' : 'Functions';
  String get euNoteLabel =>
      tr ? 'AB Düzenleyici Notu' : 'EU Regulation Note';
  String get pathwaysHeader => tr
      ? '12 Tox21 Biyolojik Aktivite Yolağı'
      : '12 Tox21 Biological Activity Pathways';

  String targetDescription(String target, String fallback) {
    if (!tr) return fallback;
    const map = {
      'NR-AR': 'Androjen Reseptörü Sinyal Yolağı',
      'NR-AR-LBD': 'Androjen Reseptörü Ligand Bağlanma Bölgesi',
      'NR-AhR': 'Aril Hidrokarbon Reseptörü Yolağı',
      'NR-Aromatase': 'Aromataz İnhibisyon Yolağı',
      'NR-ER': 'Östrojen Reseptörü Sinyal Yolağı',
      'NR-ER-LBD': 'Östrojen Reseptörü Ligand Bağlanma Bölgesi',
      'NR-PPAR-gamma': 'PPAR-Gama Nükleer Reseptör Yolağı',
      'SR-ARE': 'Antioksidan Yanıt Elemanı (Oksidatif Stres)',
      'SR-ATAD5': 'ATAD5 Genotoksisite / DNA Hasar Yanıtı',
      'SR-HSE': 'Isı Şoku Faktörü Yanıt Elemanı',
      'SR-MMP': 'Mitokondriyal Zar Potansiyeli Bozulması',
      'SR-p53': 'p53 Tümör Baskılayıcı Stres Yolağı',
    };
    return map[target] ?? fallback;
  }

  // Applicability Domain Card
  String domainTitle(bool inDomain, String confidenceLevel) {
    if (!inDomain) {
      return tr
          ? 'Uygulama Alanı Dışında (Düşük Güven)'
          : 'Out of Applicability Domain (Low Confidence)';
    }
    if (confidenceLevel == 'Moderate') {
      return tr
          ? 'Uygulama Alanı İçinde (Orta Güven)'
          : 'In Domain (Moderate Confidence)';
    }
    return tr
        ? 'Uygulama Alanı İçinde (Yüksek Güven)'
        : 'In Domain (High Confidence)';
  }

  String tanimotoText(double sim) {
    final pct = (sim * 100).toStringAsFixed(0);
    return tr
        ? 'Tox21 Eğitim Setine Maks. Tanimoto Benzerliği: ${sim.toStringAsFixed(2)} (%$pct)'
        : 'Max Tanimoto Similarity to Tox21 Training Set: ${sim.toStringAsFixed(2)} ($pct%)';
  }

  String? domainWarning(
      bool inDomain, String confidenceLevel, double sim, String? fallback) {
    if (!tr) return fallback;
    if (!inDomain) {
      return 'Uygulama alanı dışında (maks. Tanimoto=${sim.toStringAsFixed(2)} < 0.30). Yapı Tox21 eğitim bileşiklerinden belirgin biçimde farklıdır.';
    }
    if (confidenceLevel == 'Moderate') {
      return 'Tox21 eğitim setine orta düzeyde yapısal benzerlik (Tanimoto=${sim.toStringAsFixed(2)}). Tahmini dikkatli yorumlayın.';
    }
    return null;
  }

  // SHAP Chart
  String get noShapNote => tr
      ? 'SHAP analizi en yüksek sinyal veren ilk 3 yolak için hesaplanır.'
      : 'SHAP breakdown is computed for the top signaling pathways.';

  String shapBaseline(double baseValue) {
    final pct = (baseValue * 100).toStringAsFixed(1);
    return tr
        ? 'Baz beklenen olasılık: %$pct'
        : 'Baseline expected probability: $pct%';
  }

  String get shapDecreases =>
      tr ? '← Risk sinyalini azaltır' : '← Decreases risk signal';
  String get shapIncreases =>
      tr ? 'Risk sinyalini artırır →' : 'Increases risk signal →';

  String featureLabel(String feature, String fallback) {
    if (!tr) return fallback;
    const map = {
      'MolWt': 'Molekül Ağırlığı (g/mol)',
      'MolLogP': 'Lipofiliklik (LogP)',
      'TPSA': 'Kutupsal Yüzey Alanı (TPSA)',
      'NumHDonors': 'Hidrojen Bağı Verici Sayısı',
      'NumHAcceptors': 'Hidrojen Bağı Alıcı Sayısı',
      'NumRotatableBonds': 'Dönebilir Bağ Sayısı',
    };
    if (map.containsKey(feature)) return map[feature]!;
    if (fallback.startsWith('Substructure:')) {
      return fallback.replaceFirst('Substructure:', 'Alt Yapı:');
    }
    if (fallback.startsWith('Substructure Bit')) {
      return fallback
          .replaceFirst('Substructure Bit', 'Alt Yapı Biti')
          .replaceFirst('(Present)', '(Mevcut)')
          .replaceFirst('(Absent)', '(Yok)');
    }
    if (fallback.startsWith('Atom Motif:')) {
      return fallback.replaceFirst('Atom Motif:', 'Atom Motifi:');
    }
    return fallback;
  }

  /// Translate raw EU CosIng function labels into clean TR or Title-Case EN.
  String localizedCosingFunction(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.isEmpty) return raw;
    if (!tr) {
      return upper
          .split(' ')
          .map((w) => w.isEmpty
              ? w
              : (w == 'UV' || w == 'PH'
                  ? w
                  : '${w[0]}${w.substring(1).toLowerCase()}'))
          .join(' ');
    }
    const trMap = {
      'HUMECTANT': 'Nem Tutucu',
      'MOISTURISING': 'Nemlendirici',
      'EMOLLIENT': 'Yumuşatıcı',
      'SKIN CONDITIONING': 'Cilt Bakımı',
      'SKIN CONDITIONING - EMOLLIENT': 'Cilt Bakımı (Yumuşatıcı)',
      'SKIN CONDITIONING - HUMECTANT': 'Cilt Bakımı (Nem Tutucu)',
      'SKIN CONDITIONING - MISCELLANEOUS': 'Cilt Bakımı',
      'SKIN CONDITIONING - OCCLUSIVE': 'Cilt Bariyer Koruyucu',
      'SKIN PROTECTING': 'Cilt Koruyucu',
      'SOOTHING': 'Yatıştırıcı',
      'SMOOTHING': 'Pürüzsüzleştirici',
      'SOLVENT': 'Çözücü',
      'PRESERVATIVE': 'Koruyucu',
      'ANTIMICROBIAL': 'Antimikrobiyal',
      'PERFUMING': 'Parfüm / Esans',
      'FRAGRANCE': 'Parfüm / Esans',
      'MASKING': 'Koku Maskeleyici',
      'SURFACTANT': 'Yüzey Aktif',
      'SURFACTANT - CLEANSING': 'Temizleyici Yüzey Aktif',
      'SURFACTANT - EMULSIFYING': 'Emülgatör',
      'SURFACTANT - FOAM BOOSTING': 'Köpük Artırıcı',
      'SURFACTANT - HYDROTROPE': 'Çözünürleştirici',
      'SURFACTANT - SOLUBILISING': 'Çözünürleştirici',
      'EMULSIFYING': 'Emülgatör',
      'EMULSION STABILISING': 'Emülsiyon Dengeleyici',
      'STABILISING': 'Dengeleyici',
      'VISCOSITY CONTROLLING': 'Kıvam Düzenleyici',
      'GEL FORMING': 'Jel Oluşturucu',
      'CLEANSING': 'Temizleyici',
      'FOAMING': 'Köpürtücü',
      'ANTIOXIDANT': 'Antioksidan',
      'UV ABSORBER': 'UV Emici',
      'UV FILTER': 'UV Filtresi',
      'UV LIGHT ABSORBER': 'UV Filtresi',
      'LIGHT STABILIZER': 'Işık Koruyucu',
      'CHELATING': 'Şelatlayıcı',
      'BUFFERING': 'pH Düzenleyici',
      'COLORANT': 'Renklendirici',
      'COSMETIC COLORANT': 'Kozmetik Renklendirici',
      'HAIR CONDITIONING': 'Saç Bakımı',
      'HAIR DYEING': 'Saç Boyası',
      'HAIR FIXING': 'Saç Şekillendirici',
      'ANTISTATIC': 'Antistatik',
      'BINDING': 'Bağlayıcı',
      'BULKING': 'Hacim Verici',
      'OPACIFYING': 'Opaklaştırıcı',
      'ABRASIVE': 'Aşındırıcı / Peeling',
      'EXFOLIATING': 'Peeling / Arındırıcı',
      'KERATOLYTIC': 'Keratolitik',
      'FILM FORMING': 'Film Oluşturucu',
      'PLASTICISER': 'Esneklik Verici',
      'DEODORANT': 'Deodorant',
      'ANTIPERSPIRANT': 'Terleme Önleyici',
      'ASTRINGENT': 'Gözenek Sıkılaştırıcı',
      'REFRESHING': 'Ferahlatıcı',
      'TONIC': 'Tonik',
      'DENATURANT': 'Denatüran',
      'FLAVOURING': 'Aroma Verici',
      'ORAL CARE': 'Ağız Bakımı',
      'ANTI-CAKING': 'Topaklanma Önleyici',
      'ANTIFOAMING': 'Köpük Önleyici',
      'ANTIDANDRUFF': 'Kepek Önleyici',
      'ANTISEBORRHOEIC': 'Sebum Dengeleyici',
      'BLEACHING': 'Aydınlatıcı / Ağartıcı',
      'PEARLESCENT': 'Sedef Görünümü',
      'PROPELLANT': 'İtici Gaz',
      'NAIL CONDITIONING': 'Tırnak Bakımı',
      'TANNING': 'Bronzlaştırıcı',
    };
    if (trMap.containsKey(upper)) return trMap[upper]!;
    // Partial fallback for compound CosIng labels
    for (final entry in trMap.entries) {
      if (upper.startsWith(entry.key)) return entry.value;
    }
    return raw;
  }

  /// Translate backend EU CosIng regulatory notes cleanly so TR mode has zero English leaks.
  String localizedEuNote(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '';
    if (!tr) return clean;

    final lower = clean.toLowerCase();
    if (lower.startsWith('no specific annex restrictions')) {
      return 'AB Kozmetik Yönetmeliğinde kayıtlı özel bir kısıtlama bulunmuyor.';
    }
    if (lower.startsWith('prohibited substance under eu cosmetics regulation')) {
      return 'AB Kozmetik Yönetmeliği (Ek II) kapsamında kullanımı yasaklı madde.';
    }
    if (lower.startsWith('permitted preservative under eu cosmetics regulation')) {
      final maxMatch = RegExp(r'Max concentration:\s*([^);]+)').firstMatch(clean);
      if (maxMatch != null) {
        return 'AB Kozmetik Yönetmeliği (Ek V) kapsamında izin verilen koruyucu (Maks. oran: ${maxMatch.group(1)!.trim()}).';
      }
      return 'AB Kozmetik Yönetmeliği (Ek V) kapsamında izin verilen koruyucu.';
    }
    if (lower.startsWith('permitted uv filter under eu cosmetics regulation')) {
      final maxMatch = RegExp(r'Max concentration:\s*([^);]+)').firstMatch(clean);
      if (maxMatch != null) {
        return 'AB Kozmetik Yönetmeliği (Ek VI) kapsamında izin verilen UV filtresi (Maks. oran: ${maxMatch.group(1)!.trim()}).';
      }
      return 'AB Kozmetik Yönetmeliği (Ek VI) kapsamında izin verilen UV filtresi.';
    }
    if (lower.startsWith('permitted colorant under eu cosmetics regulation')) {
      return 'AB Kozmetik Yönetmeliği (Ek IV) kapsamında izin verilen renklendirici.';
    }
    if (lower.startsWith('restricted substance under eu cosmetics regulation')) {
      final maxMatch = RegExp(r'Max concentration:\s*([^);]+)').firstMatch(clean);
      if (maxMatch != null) {
        final val = maxMatch.group(1)!.trim().replaceAll('%%', '%');
        return 'AB Kozmetik Yönetmeliği (Ek III) kapsamında kısıtlı madde (Maks. oran: $val).';
      }
      return 'AB Kozmetik Yönetmeliği (Ek III) kapsamında kullanım koşullarına tabi kısıtlı madde.';
    }
    if (lower.startsWith('eu cosing restriction reference:')) {
      final ref = clean.substring('EU CosIng restriction reference:'.length).trim();
      return 'AB CosIng kısıtlama referansı: $ref';
    }
    if (lower.contains('fragrance compound mixture')) {
      return 'Koku / parfüm bileşeni karışımı.';
    }
    return 'AB CosIng yönetmelik kaydı mevcuttur.';
  }
}
