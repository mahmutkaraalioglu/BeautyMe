import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/user_models.dart';
import '../providers/auth_provider.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  String? _localValidationError;

  final _identifierCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _fullNameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool get _hasMinLen => _passwordCtrl.text.length >= 8;
  bool get _hasUpper => RegExp(r'[A-Z]').hasMatch(_passwordCtrl.text);
  bool get _hasLower => RegExp(r'[a-z]').hasMatch(_passwordCtrl.text);
  bool get _hasDigit => RegExp(r'[0-9]').hasMatch(_passwordCtrl.text);
  bool get _hasSpecial =>
      RegExp(r'[^A-Za-z0-9]').hasMatch(_passwordCtrl.text);
  bool get _isPasswordStrong =>
      _hasMinLen && _hasUpper && _hasLower && _hasDigit && _hasSpecial;

  String _signupSkinType = 'normal';
  final Set<String> _signupAllergies = {};

  static const _quickAllergens = [
    'PARFUM',
    'LIMONENE',
    'LINALOOL',
    'METHYLPARABEN',
    'SODIUM LAURYL SULFATE',
  ];

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _fullNameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = AppStrings.read(context);
    final auth = context.read<AuthProvider>();
    setState(() => _localValidationError = null);

    bool ok;
    if (_isRegisterMode) {
      if (!_isPasswordStrong) {
        setState(() => _localValidationError = s.pwPolicyError);
        return;
      }
      ok = await auth.register(
        username: _usernameCtrl.text,
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
        fullName: _fullNameCtrl.text,
        initialProfile: UserProfile(
          fullName: _fullNameCtrl.text.trim(),
          skinType: _signupSkinType,
          allergies: _signupAllergies.toList(),
        ),
      );
    } else {
      ok = await auth.login(_identifierCtrl.text, _passwordCtrl.text);
    }
    if (ok && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.spa_rounded,
                color: AppTheme.accentColor(context), size: 22),
            const SizedBox(width: 8),
            const Text('CosmeticXAI'),
          ],
        ),
        actions: const [LanguageToggleButton()],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero Gradient Banner
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AppTheme.summaryGrad(context),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                      color: AppTheme.borderColor(context), width: 1.2),
                  boxShadow: AppTheme.cardShadow(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.cardBg(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.face_retouching_natural_rounded,
                            color: AppTheme.accentColor(context),
                            size: 26,
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s.authHeadline,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.accentDeepColor(context),
                                ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      s.authSubheadline,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textPrimary(context),
                            height: 1.35,
                          ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),

              // Login / Register Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.cardBg(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: AppTheme.borderColor(context), width: 1.2),
                  boxShadow: AppTheme.cardShadow(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(value: false, label: Text(s.loginTab)),
                        ButtonSegment(value: true, label: Text(s.registerTab)),
                      ],
                      selected: {_isRegisterMode},
                      onSelectionChanged: (sel) {
                        auth.clearError();
                        setState(() => _isRegisterMode = sel.first);
                      },
                    ),
                    const SizedBox(height: 14),
                    if (!_isRegisterMode) ...[
                      TextField(
                        controller: _identifierCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.identifierLabel,
                          prefixIcon: Icon(Icons.person_outline_rounded,
                              color: AppTheme.accentColor(context)),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _fullNameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.fullNameLabel,
                          prefixIcon: Icon(Icons.badge_outlined,
                              color: AppTheme.accentColor(context)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _usernameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.usernameLabel,
                          prefixIcon: Icon(Icons.alternate_email_rounded,
                              color: AppTheme.accentColor(context)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.emailOptionalLabel,
                          prefixIcon: Icon(Icons.email_outlined,
                              color: AppTheme.accentColor(context)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: _obscurePassword,
                      onChanged: (_) =>
                          setState(() => _localValidationError = null),
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: s.passwordLabel,
                        prefixIcon: Icon(Icons.lock_outline_rounded,
                            color: AppTheme.accentColor(context)),
                        suffixIcon: IconButton(
                          tooltip: s.showPasswordTooltip,
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppTheme.accentColor(context),
                          ),
                          onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                    ),
                    if (_isRegisterMode) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.subtleBg(context),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: AppTheme.borderColor(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _PasswordRuleRow(
                                met: _hasMinLen, label: s.pwRuleLength),
                            _PasswordRuleRow(
                                met: _hasUpper, label: s.pwRuleUpper),
                            _PasswordRuleRow(
                                met: _hasLower, label: s.pwRuleLower),
                            _PasswordRuleRow(
                                met: _hasDigit, label: s.pwRuleDigit),
                            _PasswordRuleRow(
                                met: _hasSpecial, label: s.pwRuleSpecial),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.skinTypeSection,
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ['normal', 'dry', 'oily', 'combination', 'sensitive']
                            .map(
                              (skin) => ChoiceChip(
                                label: Text(s.skinTypeLabel(skin)),
                                selected: _signupSkinType == skin,
                                selectedColor: AppTheme.pillBg(context),
                                onSelected: (_) =>
                                    setState(() => _signupSkinType = skin),
                              ),
                            )
                            .toList(),
                      ),
                      SizedBox(height: 10),
                      Text(
                        s.quickAllergensLabel,
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: _quickAllergens
                            .map(
                              (alg) => FilterChip(
                                label: Text(alg, style: TextStyle(fontSize: 11.5)),
                                selected: _signupAllergies.contains(alg),
                                selectedColor: AppTheme.pillBg(context),
                                onSelected: (sel) => setState(() {
                                  if (sel) {
                                    _signupAllergies.add(alg);
                                  } else {
                                    _signupAllergies.remove(alg);
                                  }
                                }),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    if (_localValidationError != null ||
                        auth.errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.isDark(context)
                              ? const Color(0xFF2B1822)
                              : const Color(0xFFFFEDF1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFE57388),
                          ),
                        ),
                        child: Text(
                          _localValidationError ?? auth.errorMessage!,
                          style: TextStyle(
                            color: AppTheme.isDark(context)
                                ? const Color(0xFFF28B9C)
                                : const Color(0xFFC62845),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: 14),
                    Container(
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: auth.isBusy
                            ? null
                            : AppTheme.buttonGrad(context),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                        ),
                        onPressed: auth.isBusy ? null : _submit,
                        child: auth.isBusy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : Text(_isRegisterMode
                                ? s.signUpButton
                                : s.signInButton),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Quick Demo & Guest Options
              OutlinedButton.icon(
                onPressed: auth.isBusy
                    ? null
                    : () async {
                        final ok = await auth.loginWithDemo();
                        if (ok && context.mounted && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                icon: Icon(Icons.auto_awesome_rounded,
                    color: AppTheme.accentColor(context)),
                label: Text(s.demoSignInButton),
              ),
              SizedBox(height: 6),
              TextButton(
                onPressed: auth.isBusy
                    ? null
                    : () {
                        auth.continueAsGuest();
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                child: Text(
                  s.guestButton,
                  style: TextStyle(
                    color: AppTheme.textMuted(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasswordRuleRow extends StatelessWidget {
  final bool met;
  final String label;

  const _PasswordRuleRow({required this.met, required this.label});

  @override
  Widget build(BuildContext context) {
    final okColor = AppTheme.isDark(context)
        ? const Color(0xFF66D1BE)
        : Colors.teal.shade700;
    final pendingColor = AppTheme.textMuted(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 15,
            color: met ? okColor : pendingColor,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: met ? FontWeight.w700 : FontWeight.w500,
                color: met ? okColor : pendingColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
