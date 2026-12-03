import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/analysis_response.dart';
import '../models/user_models.dart';
import '../providers/analysis_provider.dart';
import '../providers/auth_provider.dart';
import 'auth_screen.dart';
import 'results_summary_screen.dart';

class ProfileAndHistoryScreen extends StatefulWidget {
  final int initialSubTab;
  final bool showAppBar;

  const ProfileAndHistoryScreen({
    super.key,
    this.initialSubTab = 0,
    this.showAppBar = true,
  });

  @override
  State<ProfileAndHistoryScreen> createState() =>
      _ProfileAndHistoryScreenState();
}

class _ProfileAndHistoryScreenState extends State<ProfileAndHistoryScreen> {
  late int _subTab = widget.initialSubTab; // 0: Skin & Allergies Form, 1: History

  late TextEditingController _fullNameCtrl;
  late TextEditingController _notesCtrl;
  final TextEditingController _allergenSearchCtrl = TextEditingController();

  String _ageGroup = '25-34';
  String _skinType = 'normal';
  final Set<String> _skinConcerns = {};
  final Set<String> _avoidGroups = {};
  final Set<String> _allergies = {};

  List<IngredientSearchItem> _allergenSuggestions = [];
  Timer? _debounce;
  String? _loadedProfileStamp;

  static const _ageGroups = ['18-24', '25-34', '35-44', '45+'];
  static const _skinTypes = [
    'normal',
    'dry',
    'oily',
    'combination',
    'sensitive',
    'atopic',
  ];
  static const _concernKeys = [
    'acne_prone',
    'rosacea_redness',
    'eczema_barrier',
    'hyperpigmentation',
    'pregnancy_nursing',
  ];
  static const _avoidKeys = [
    'parabens',
    'fragrance',
    'sulfates',
    'drying_alcohols',
    'silicones',
    'chemical_uv',
    'formaldehyde_releasers',
  ];
  static const _commonAllergens = [
    'PARFUM',
    'LIMONENE',
    'LINALOOL',
    'CITRONELLOL',
    'METHYLPARABEN',
    'METHYLISOTHIAZOLINONE',
    'SODIUM LAURYL SULFATE',
    'BENZYL ALCOHOL',
    'OXYBENZONE',
  ];

  @override
  void initState() {
    super.initState();
    _fullNameCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
    final auth = context.read<AuthProvider>();
    _syncFromAuth(auth);
    if (_subTab == 1 && auth.isLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) auth.loadHistory();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    final stamp = '${auth.user?.id}_${auth.profile.updatedAt}_${auth.isGuest}';
    if (stamp != _loadedProfileStamp) {
      _syncFromAuth(auth);
    }
  }

  void _syncFromAuth(AuthProvider auth) {
    final p = auth.profile;
    _loadedProfileStamp =
        '${auth.user?.id}_${p.updatedAt}_${auth.isGuest}';
    _fullNameCtrl.text =
        p.fullName.isNotEmpty ? p.fullName : (auth.user?.fullName ?? '');
    _notesCtrl.text = p.notes;
    _ageGroup = p.ageGroup;
    _skinType = p.skinType;
    _skinConcerns
      ..clear()
      ..addAll(p.skinConcerns);
    _avoidGroups
      ..clear()
      ..addAll(p.avoidGroups);
    _allergies
      ..clear()
      ..addAll(p.allergies);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _fullNameCtrl.dispose();
    _notesCtrl.dispose();
    _allergenSearchCtrl.dispose();
    super.dispose();
  }

  void _onAllergenSearchChanged(String val) {
    _debounce?.cancel();
    if (val.trim().length < 2) {
      setState(() => _allergenSuggestions = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      final api = context.read<AuthProvider>().apiService;
      final res = await api.searchIngredients(val, limit: 6);
      if (!mounted) return;
      setState(() => _allergenSuggestions = res);
    });
  }

  void _addAllergen(String raw) {
    final clean = raw.trim().toUpperCase();
    if (clean.isEmpty) return;
    setState(() {
      _allergies.add(clean);
      _allergenSearchCtrl.clear();
      _allergenSuggestions = [];
    });
  }

  Future<void> _saveProfile() async {
    final s = AppStrings.read(context);
    final auth = context.read<AuthProvider>();
    final updated = UserProfile(
      fullName: _fullNameCtrl.text.trim(),
      ageGroup: _ageGroup,
      skinType: _skinType,
      skinConcerns: _skinConcerns.toList(),
      allergies: _allergies.toList(),
      avoidGroups: _avoidGroups.toList(),
      notes: _notesCtrl.text.trim(),
    );
    final ok = await auth.saveProfile(updated);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(s.profileSavedMsg),
        ),
      );
    } else if (auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage!)),
      );
    }
  }

  Future<void> _openSavedScan(ScanHistoryItem item) async {
    final auth = context.read<AuthProvider>();
    final analysis = context.read<AnalysisProvider>();
    final loaded = await auth.apiService.fetchHistoryDetail(item.id);
    if (!mounted) return;
    if (loaded != null) {
      analysis.setResponseDirectly(
        loaded,
        productName: item.productName,
        brands: item.brands,
        barcode: item.barcode,
        rawText: item.rawText,
      );
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ResultsSummaryScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final auth = context.watch<AuthProvider>();

    final body = Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // User Header Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: AppTheme.summaryGrad(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: AppTheme.borderColor(context), width: 1.2),
                    boxShadow: AppTheme.cardShadow(context),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppTheme.cardBg(context),
                        child: Text(
                          (auth.user?.displayName ?? 'G')
                              .substring(0, 1)
                              .toUpperCase(),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.accentColor(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.isLoggedIn
                                  ? auth.user!.displayName
                                  : (s.tr ? 'Misafir Kullanıcı' : 'Guest User'),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.accentDeepColor(context),
                                  ),
                            ),
                            Text(
                              auth.isLoggedIn
                                  ? '@${auth.user!.username}${auth.user!.email != null ? ' • ${auth.user!.email}' : ''}'
                                  : s.signInRequiredBanner,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppTheme.textPrimary(context),
                                  ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await auth.logout();
                          if (context.mounted) {
                            Navigator.of(context)
                                .popUntil((route) => route.isFirst);
                          }
                        },
                        icon: Icon(Icons.logout_rounded, size: 17),
                        label: Text(s.logoutButton),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.accentDeepColor(context),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      icon: const Icon(Icons.assignment_ind_outlined, size: 17),
                      label: Text(s.profileSubTabForm),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: const Icon(Icons.favorite_outline_rounded, size: 17),
                      label: Text(s.profileSubTabWardrobe),
                    ),
                  ],
                  selected: {_subTab},
                  onSelectionChanged: (sel) {
                    setState(() => _subTab = sel.first);
                    if (sel.first == 1 && auth.isLoggedIn) {
                      auth.loadHistory();
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (_subTab == 0)
                  _buildProfileForm(s, auth)
                else
                  _buildWardrobeAndHistory(s, auth),
              ],
            ),
          ),
        ),
        if (_subTab == 0)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: BoxDecoration(
              color: AppTheme.canvasBg(context),
              border: Border(
                top: BorderSide(color: AppTheme.borderColor(context), width: 1.1),
              ),
              boxShadow: AppTheme.cardShadow(context),
            ),
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                gradient: auth.isBusy ? null : AppTheme.buttonGrad(context),
                borderRadius: BorderRadius.circular(15),
              ),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                ),
                onPressed: auth.isBusy ? null : _saveProfile,
                icon: const Icon(Icons.save_rounded),
                label: Text(s.saveProfileButton),
              ),
            ),
          ),
      ],
    );

    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        title: Text(_subTab == 1 ? s.hubHistoryTitle : s.hubProfileCardTitle),
        actions: const [LanguageToggleButton()],
      ),
      body: SafeArea(child: body),
    );
  }

  Widget _buildProfileForm(AppStrings s, AuthProvider auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Basic Details + Skin Type
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.borderColor(context)),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _fullNameCtrl,
                decoration: InputDecoration(
                  labelText: s.fullNameLabel,
                  prefixIcon: Icon(Icons.badge_outlined,
                      color: AppTheme.accentColor(context)),
                ),
              ),
              SizedBox(height: 12),
              Text(
                s.ageGroupLabel,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                children: _ageGroups
                    .map(
                      (ag) => ChoiceChip(
                        label: Text(ag),
                        selected: _ageGroup == ag,
                        selectedColor: AppTheme.pillBg(context),
                        onSelected: (_) => setState(() => _ageGroup = ag),
                      ),
                    )
                    .toList(),
              ),
              SizedBox(height: 12),
              Text(
                s.skinTypeSection,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: _skinTypes
                    .map(
                      (st) => ChoiceChip(
                        label: Text(s.skinTypeLabel(st)),
                        selected: _skinType == st,
                        selectedColor: AppTheme.pillBg(context),
                        onSelected: (_) => setState(() => _skinType = st),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
        SizedBox(height: 12),

        // Personal Allergens Watchlist
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.borderColor(context)),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.medical_information_outlined,
                      size: 18, color: Color(0xFFD13B52)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      s.allergiesSection,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _allergenSearchCtrl,
                      onChanged: _onAllergenSearchChanged,
                      onSubmitted: _addAllergen,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: s.allergenInputHint,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _addAllergen(_allergenSearchCtrl.text),
                    child: Text(s.addAllergenButton),
                  ),
                ],
              ),
              if (_allergenSuggestions.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.canvasBg(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    children: _allergenSuggestions
                        .map(
                          (item) => ListTile(
                            dense: true,
                            title: Text(item.inciName,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600)),
                            trailing: Icon(Icons.add_circle_outline,
                                color: AppTheme.accentColor(context), size: 19),
                            onTap: () => _addAllergen(item.inciName),
                          ),
                        )
                        .toList(),
                  ),
                ),
              if (_allergies.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _allergies
                      .map(
                        (alg) => InputChip(
                          label: Text(
                            alg,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB3263E),
                            ),
                          ),
                          backgroundColor: const Color(0xFFFFEDF1),
                          side: const BorderSide(color: Color(0xFFF0A6B4)),
                          deleteIconColor: const Color(0xFFB3263E),
                          onDeleted: () =>
                              setState(() => _allergies.remove(alg)),
                        ),
                      )
                      .toList(),
                ),
              ],
              SizedBox(height: 10),
              Text(
                s.quickAllergensLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppTheme.textMuted(context),
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _commonAllergens
                    .where((a) => !_allergies.contains(a))
                    .map(
                      (alg) => ActionChip(
                        avatar: Icon(Icons.add,
                            size: 14, color: AppTheme.accentColor(context)),
                        label: Text(alg, style: const TextStyle(fontSize: 11)),
                        onPressed: () => _addAllergen(alg),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
        SizedBox(height: 12),

        // Conditions + Free-From Preferences
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.borderColor(context)),
            boxShadow: AppTheme.cardShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.skinConcernsSection,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _concernKeys
                    .map(
                      (c) => FilterChip(
                        label: Text(s.skinConcernLabel(c)),
                        selected: _skinConcerns.contains(c),
                        selectedColor: AppTheme.pillBg(context),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _skinConcerns.add(c);
                          } else {
                            _skinConcerns.remove(c);
                          }
                        }),
                      ),
                    )
                    .toList(),
              ),
              Divider(height: 22, color: AppTheme.borderColor(context)),
              Text(
                s.avoidGroupsSection,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _avoidKeys
                    .map(
                      (g) => FilterChip(
                        label: Text(s.avoidGroupLabel(g)),
                        selected: _avoidGroups.contains(g),
                        selectedColor: AppTheme.pillBg(context),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _avoidGroups.add(g);
                          } else {
                            _avoidGroups.remove(g);
                          }
                        }),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: s.notesLabel,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWardrobeAndHistory(AppStrings s, AuthProvider auth) {
    if (!auth.isLoggedIn) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.cardBg(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.borderColor(context)),
        ),
        child: Column(
          children: [
            Icon(Icons.lock_person_outlined,
                size: 40, color: AppTheme.accentColor(context)),
            SizedBox(height: 8),
            Text(
              s.signInRequiredBanner,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textPrimary(context)),
            ),
            SizedBox(height: 10),
            FilledButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AuthScreen()),
                );
              },
              child: Text(s.signInButton),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          value: auth.favoritesOnly,
          onChanged: (val) => auth.loadHistory(favoritesOnly: val),
          title: Text(
            s.favoritesOnlyFilter,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
          ),
          activeThumbColor: AppTheme.accentColor(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppTheme.borderColor(context)),
          ),
          tileColor: AppTheme.cardBg(context),
        ),
        const SizedBox(height: 10),
        if (auth.isLoadingHistory)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (auth.history.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.cardBg(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Text(
              s.historyEmpty,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textMuted(context)),
            ),
          )
        else
          ...auth.history.map((item) {
            final score = item.compatibilityScore ?? 100;
            final col = item.verdictLevel == 'avoid'
                ? const Color(0xFFC62845)
                : (item.verdictLevel == 'caution'
                    ? Colors.deepOrange.shade700
                    : Colors.teal.shade700);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: AppTheme.cardBg(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderColor(context)),
                boxShadow: AppTheme.cardShadow(context),
              ),
              child: ListTile(
                onTap: () => _openSavedScan(item),
                leading: CircleAvatar(
                  backgroundColor: col.withValues(alpha: 0.13),
                  child: Text(
                    '%$score',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: col,
                    ),
                  ),
                ),
                title: Text(
                  item.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${item.analyzedCount}/${item.totalParsed} ML • ${item.createdAt.split("T").first}',
                  style: TextStyle(
                      fontSize: 12, color: AppTheme.textMuted(context)),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        item.isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: item.isFavorite
                            ? const Color(0xFFD13B52)
                            : AppTheme.accentColor(context),
                      ),
                      onPressed: () =>
                          auth.toggleScanFavorite(item.id, !item.isFavorite),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline,
                          size: 20, color: AppTheme.textMuted(context)),
                      onPressed: () => auth.deleteScan(item.id),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
