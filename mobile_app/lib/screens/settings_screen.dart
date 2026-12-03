import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_constants.dart';
import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../providers/auth_provider.dart';
import 'auth_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _aboutTapCount = 0;

  Future<void> _onAboutTapped() async {
    _aboutTapCount += 1;
    if (_aboutTapCount < 5) return;
    _aboutTapCount = 0;
    await _openHiddenServerDialog();
  }

  Future<void> _openHiddenServerDialog() async {
    final s = AppStrings.read(context);
    final api = context.read<AuthProvider>().apiService;
    final urlCtrl = TextEditingController(text: ApiConstants.baseUrl);
    final keyCtrl = TextEditingController(text: ApiConstants.appKey);
    bool testing = false;
    String? statusMsg;
    bool? statusOk;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: AppTheme.cardBg(ctx),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppTheme.borderColor(ctx)),
          ),
          title: Text(s.tr
              ? 'Geliştirici: Sunucu Adresi'
              : 'Developer: Server URL'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr
                      ? 'Cloudflare Tunnel (https://...trycloudflare.com) veya bulut adresinizi yapıştırın.'
                      : 'Paste your Cloudflare Tunnel (https://...trycloudflare.com) or cloud URL.',
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppTheme.textMuted(ctx)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'HTTPS API URL',
                    hintText: 'https://xxxx.trycloudflare.com/api/v1',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: s.tr
                        ? 'Uygulama Anahtarı (İsteğe Bağlı)'
                        : 'App Key (Optional)',
                  ),
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    statusMsg!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: statusOk == true
                          ? Colors.teal.shade500
                          : const Color(0xFFE0526A),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: testing
                  ? null
                  : () async {
                      await ApiConstants.resetToDefault();
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      _showSnack(s.tr
                          ? 'Varsayılan sunucuya dönüldü.'
                          : 'Reset to default server.');
                    },
              child: Text(s.tr ? 'Sıfırla' : 'Reset'),
            ),
            FilledButton(
              onPressed: testing
                  ? null
                  : () async {
                      setModalState(() {
                        testing = true;
                        statusMsg = null;
                      });
                      final ok =
                          await api.pingHealth(testBaseUrl: urlCtrl.text);
                      if (!ctx.mounted) return;
                      if (ok) {
                        await ApiConstants.setCustomConfig(
                          urlCtrl.text,
                          appKey: keyCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _showSnack(s.tr
                            ? 'Sunucu bağlantısı doğrulandı ve kaydedildi!'
                            : 'Server connection verified and saved!');
                      } else {
                        setModalState(() {
                          testing = false;
                          statusOk = false;
                          statusMsg = s.tr
                              ? 'Bağlanılamadı. Adresi ve tünelin açık olduğunu kontrol edin.'
                              : 'Could not reach server. Verify URL and active tunnel.';
                        });
                      }
                    },
              child: Text(testing
                  ? (s.tr ? 'Test ediliyor...' : 'Testing...')
                  : (s.tr ? 'Test Et ve Kaydet' : 'Test & Save')),
            ),
          ],
        ),
      ),
    );
    urlCtrl.dispose();
    keyCtrl.dispose();
  }
  Future<void> _handleLogout() async {
    final auth = context.read<AuthProvider>();
    await auth.logout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(msg),
      ),
    );
  }

  Future<void> _openChangePasswordDialog() async {
    final s = AppStrings.read(context);
    final auth = context.read<AuthProvider>();
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    bool obscureCur = true;
    bool obscureNew = true;
    String? errMsg;
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final pw = newCtrl.text;
          final hasLen = pw.length >= 8;
          final hasUpper = RegExp(r'[A-Z]').hasMatch(pw);
          final hasLower = RegExp(r'[a-z]').hasMatch(pw);
          final hasDigit = RegExp(r'[0-9]').hasMatch(pw);
          final hasSpec = RegExp(r'[^A-Za-z0-9]').hasMatch(pw);
          final isStrong =
              hasLen && hasUpper && hasLower && hasDigit && hasSpec;

          return AlertDialog(
            backgroundColor: AppTheme.cardBg(ctx),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: AppTheme.borderColor(ctx)),
            ),
            title: Text(s.changePasswordTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: curCtrl,
                    obscureText: obscureCur,
                    decoration: InputDecoration(
                      labelText: s.currentPasswordLabel,
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureCur
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                        ),
                        onPressed: () =>
                            setModalState(() => obscureCur = !obscureCur),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newCtrl,
                    obscureText: obscureNew,
                    onChanged: (_) => setModalState(() => errMsg = null),
                    decoration: InputDecoration(
                      labelText: s.newPasswordLabel,
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                        ),
                        onPressed: () =>
                            setModalState(() => obscureNew = !obscureNew),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _RuleCheck(met: hasLen, label: s.pwRuleLength),
                  _RuleCheck(met: hasUpper, label: s.pwRuleUpper),
                  _RuleCheck(met: hasLower, label: s.pwRuleLower),
                  _RuleCheck(met: hasDigit, label: s.pwRuleDigit),
                  _RuleCheck(met: hasSpec, label: s.pwRuleSpecial),
                  if (errMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errMsg!,
                      style: TextStyle(
                        color: AppTheme.isDark(ctx)
                            ? const Color(0xFFF28B9C)
                            : const Color(0xFFC62845),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (!isStrong) {
                          setModalState(() => errMsg = s.pwPolicyError);
                          return;
                        }
                        setModalState(() {
                          busy = true;
                          errMsg = null;
                        });
                        final resErr = await auth.changePassword(
                          currentPassword: curCtrl.text,
                          newPassword: newCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        if (resErr == null) {
                          Navigator.of(ctx).pop();
                          _showSnack(s.passwordChangedMsg);
                        } else {
                          setModalState(() {
                            busy = false;
                            errMsg = resErr;
                          });
                        }
                      },
                child: Text(s.changePasswordTitle),
              ),
            ],
          );
        },
      ),
    );
    curCtrl.dispose();
    newCtrl.dispose();
  }

  Future<void> _confirmClearHistory() async {
    final s = AppStrings.read(context);
    final auth = context.read<AuthProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardBg(ctx),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppTheme.borderColor(ctx)),
        ),
        title: Text(s.clearHistoryTitle),
        content: Text(s.clearHistoryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.clearListButton),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final ok = await auth.clearAllHistory();
      if (ok && mounted) _showSnack(s.historyClearedMsg);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final s = AppStrings.read(context);
    final auth = context.read<AuthProvider>();
    final isDemo = auth.user?.isDemo ?? false;
    final pwCtrl = TextEditingController();
    bool obscure = true;
    String? errMsg;
    bool busy = false;

    final deleted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: AppTheme.cardBg(ctx),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppTheme.borderColor(ctx)),
          ),
          title: Text(
            s.deleteAccountTitle,
            style: TextStyle(
              color: AppTheme.isDark(ctx)
                  ? const Color(0xFFF28B9C)
                  : const Color(0xFFC62845),
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.deleteAccountConfirm),
              if (!isDemo) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: pwCtrl,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: s.currentPasswordLabel,
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                      onPressed: () => setModalState(() => obscure = !obscure),
                    ),
                  ),
                ),
              ],
              if (errMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errMsg!,
                  style: TextStyle(
                    color: AppTheme.isDark(ctx)
                        ? const Color(0xFFF28B9C)
                        : const Color(0xFFC62845),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC62845),
                foregroundColor: Colors.white,
              ),
              onPressed: busy
                  ? null
                  : () async {
                      setModalState(() {
                        busy = true;
                        errMsg = null;
                      });
                      final err = await auth.deleteMyAccount(
                        password: isDemo ? null : pwCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      if (err == null) {
                        Navigator.of(ctx).pop(true);
                      } else {
                        setModalState(() {
                          busy = false;
                          errMsg = err;
                        });
                      }
                    },
              child: Text(s.deleteAccountConfirmBtn),
            ),
          ],
        ),
      ),
    );
    pwCtrl.dispose();

    if (deleted == true && mounted) {
      _showSnack(s.accountDeletedMsg);
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final lang = context.watch<LanguageProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final auth = context.watch<AuthProvider>();
    final dangerColor = AppTheme.isDark(context)
        ? const Color(0xFFF28B9C)
        : const Color(0xFFC62845);

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        title: Text(s.hubSettingsTitle),
        actions: const [LanguageToggleButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Appearance / Theme Card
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
                    Icon(
                      themeProvider.isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: AppTheme.accentColor(context),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.settingsThemeTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined, size: 17),
                        label: Text(s.themeLightLabel),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined, size: 17),
                        label: Text(s.themeDarkLabel),
                      ),
                    ],
                    selected: {themeProvider.themeMode},
                    onSelectionChanged: (sel) =>
                        themeProvider.setThemeMode(sel.first),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Language Card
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
                    Icon(Icons.translate_rounded,
                        color: AppTheme.accentColor(context), size: 20),
                    const SizedBox(width: 8),
                    Text(
                      s.settingsLanguageTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<AppLanguage>(
                    segments: const [
                      ButtonSegment(
                          value: AppLanguage.tr, label: Text('Türkçe')),
                      ButtonSegment(
                          value: AppLanguage.en, label: Text('English')),
                    ],
                    selected: {lang.language},
                    onSelectionChanged: (sel) => lang.setLanguage(sel.first),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Account Security & Data Management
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
                    Icon(Icons.shield_outlined,
                        color: AppTheme.accentColor(context), size: 20),
                    const SizedBox(width: 8),
                    Text(
                      s.settingsSecuritySection,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.pillBg(context),
                    child: Icon(Icons.person_outline_rounded,
                        color: AppTheme.accentDeepColor(context)),
                  ),
                  title: Text(
                    auth.isLoggedIn ? auth.user!.displayName : s.hubAuthTitle,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    auth.isLoggedIn
                        ? '@${auth.user!.username}'
                        : s.hubAuthSubtitle,
                  ),
                  trailing: auth.isLoggedIn
                      ? OutlinedButton(
                          onPressed: _handleLogout,
                          child: Text(s.logoutButton),
                        )
                      : FilledButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const AuthScreen()),
                            );
                          },
                          child: Text(s.signInButton),
                        ),
                ),
                if (auth.isLoggedIn) ...[
                  Divider(color: AppTheme.borderColor(context)),
                  if (!(auth.user?.isDemo ?? false))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.password_rounded,
                          color: AppTheme.accentColor(context), size: 20),
                      title: Text(s.changePasswordTitle,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: Icon(Icons.chevron_right_rounded,
                          color: AppTheme.textMuted(context)),
                      onTap: _openChangePasswordDialog,
                    ),
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.cleaning_services_outlined,
                        color: AppTheme.accentColor(context), size: 20),
                    title: Text(s.clearHistoryTitle,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    trailing: Icon(Icons.chevron_right_rounded,
                        color: AppTheme.textMuted(context)),
                    onTap: _confirmClearHistory,
                  ),
                  if (!(auth.user?.isDemo ?? false))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_forever_outlined,
                          color: dangerColor, size: 20),
                      title: Text(
                        s.deleteAccountTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: dangerColor,
                        ),
                      ),
                      trailing:
                          Icon(Icons.chevron_right_rounded, color: dangerColor),
                      onTap: _confirmDeleteAccount,
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 4. FAQ & Scientific Guide
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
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
                    Icon(Icons.help_outline_rounded,
                        color: AppTheme.accentColor(context), size: 20),
                    const SizedBox(width: 8),
                    Text(
                      s.settingsFaqTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...s.faqItems.map(
                  (item) => Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 10),
                      title: Text(
                        item['q'] ?? '',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      children: [
                        Text(
                          item['a'] ?? '',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppTheme.textMuted(context),
                                height: 1.42,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 5. About CosmeticXAI (Tap 5 times to unlock hidden developer server switcher)
          GestureDetector(
            onTap: _onAboutTapped,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: AppTheme.bentoGrad(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderColor(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.settingsAboutTitle,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accentDeepColor(context),
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.settingsAboutBody,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textPrimary(context),
                          height: 1.4,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleCheck extends StatelessWidget {
  final bool met;
  final String label;

  const _RuleCheck({required this.met, required this.label});

  @override
  Widget build(BuildContext context) {
    final okColor = AppTheme.isDark(context)
        ? const Color(0xFF66D1BE)
        : Colors.teal.shade700;
    final muted = AppTheme.textMuted(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 14,
            color: met ? okColor : muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: met ? FontWeight.w700 : FontWeight.w500,
                color: met ? okColor : muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
