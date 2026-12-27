import 'dart:async';
import 'package:flutter/gestures.dart';
import '../../providers/app_settings_provider.dart';
import '../../services/core/logger_service.dart';
import 'guest_quick_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/router_guard.dart';
import '../../providers/app_state.dart';
import 'auth_error_formatter.dart';
import 'google_auth_button.dart';

class LoginForm extends StatefulWidget {
  final VoidCallback? onSwitchToRegister;

  const LoginForm({super.key, this.onSwitchToRegister});

  @override
  State<LoginForm> createState() => LoginFormState();
}

class LoginFormState extends State<LoginForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;
  bool _isUnconfirmedEmailError = false;
  bool _resendingConfirmation = false;
  final bool _guestLoading = false;

  // Zaštita od brute-force pogađanja lozinki
  int _failedAttempts = 0;
  int _lockoutSeconds = 0;
  Timer? _lockoutTimer;
  bool get _isLockedOut => _lockoutSeconds > 0;
  static const int _maxFailedAttempts = 5;

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _startLockout(int seconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutSeconds = seconds;
      _error =
          'Previše neuspešnih pokušaja. Sačekajte $seconds sekundi pre ponovnog pokušaja.';
    });
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lockoutSeconds <= 1) {
        timer.cancel();
        setState(() {
          _lockoutSeconds = 0;
          _error = null;
        });
      } else {
        setState(() {
          _lockoutSeconds--;
          _error =
              'Previše neuspešnih pokušaja. Sačekajte $_lockoutSeconds sekundi pre ponovnog pokušaja.';
        });
      }
    });
  }

  Future<void> _submit() async {
    if (_isLockedOut) {
      setState(() => _error =
          'Previše neuspešnih pokušaja. Sačekajte $_lockoutSeconds sekundi pre ponovnog pokušaja.');
      return;
    }

    setState(() {
      _error = null;
      _isUnconfirmedEmailError = false;
    });
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Unesite email i lozinku.');
      return;
    }
    final appState = context.read<AppState>()..setLoading(true);
    try {
      await appState.authService.signInWithEmail(
        _email.text.trim(),
        _password.text,
      );
      _failedAttempts = 0;
      _lockoutTimer?.cancel();
      _lockoutSeconds = 0;
      appState.setLoading(false);
      if (mounted) {
        final rawReturnTo =
            GoRouterState.of(context).uri.queryParameters['returnTo'];
        context.go(sanitizeReturnTo(rawReturnTo) ?? '/');
      }
    } catch (e) {
      if (mounted) {
        final rawLower = e.toString().toLowerCase();
        final isUnconfirmed = rawLower.contains('email not confirmed') ||
            rawLower.contains('not confirmed');
        if (!isUnconfirmed) {
          _failedAttempts++;
          if (_failedAttempts >= _maxFailedAttempts) {
            _startLockout(30);
          }
        }
        final errorMsg = formatAuthError(e);
        setState(() {
          _error = errorMsg;
          _isUnconfirmedEmailError = isUnconfirmed;
        });
      }
    } finally {
      appState.setLoading(false);
    }
  }

  Future<void> _guestWithMode(MarketMode mode) async {
    unawaited(context.read<AppSettingsProvider>().setMarketMode(mode));
    await _guest();
  }

  Future<void> _guest() async {
    final appState = context.read<AppState>();
    if (appState.authService.currentSupabaseUser?.isAnonymous == true) {
      try {
        await appState.authService.signOut();
      } catch (e) {
        LoggerService.warning('signOut guest failed in _guest',
            extra: {'error': e.toString()});
      }
    }
    if (mounted) {
      try {
        context.go('/');
      } catch (e) {
        LoggerService.warning('Navigation to / failed in _guest',
            extra: {'error': e.toString()});
      }
    }
  }

  Future<void> _resendConfirmation() async {
    final email = _email.text.trim();
    if (email.isEmpty) return;
    setState(() => _resendingConfirmation = true);
    try {
      await context.read<AppState>().authService.resendConfirmationEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Novi link za aktivaciju naloga je poslat na vaš email. Proverite i Spam/Nepoželjno.'),
            backgroundColor: Color(0xFF2E7D32),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(formatAuthError(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _resendingConfirmation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isAppLoading = context.select((AppState s) => s.isLoading);

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _email,
            enabled: !_isLockedOut && !isAppLoading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email, AutofillHints.username],
            decoration: InputDecoration(
              labelText: 'Email',
              hintText: 'primer@email.com',
              prefixIcon: const Icon(Icons.email_outlined),
              filled: true,
              fillColor:
                  isDark ? const Color(0xFF1E241F) : const Color(0xFFF6F8F6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: isDark ? Colors.white24 : const Color(0xFFD6DFD6)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: isDark ? Colors.white24 : const Color(0xFFD6DFD6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    BorderSide(color: theme.colorScheme.primary, width: 1.8),
              ),
            ),
            onSubmitted: (_) => _isLockedOut || isAppLoading ? null : _submit(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _password,
            enabled: !_isLockedOut && !isAppLoading,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Lozinka',
              prefixIcon: const Icon(Icons.lock_outline),
              filled: true,
              fillColor:
                  isDark ? const Color(0xFF1E241F) : const Color(0xFFF6F8F6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: isDark ? Colors.white24 : const Color(0xFFD6DFD6)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: isDark ? Colors.white24 : const Color(0xFFD6DFD6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    BorderSide(color: theme.colorScheme.primary, width: 1.8),
              ),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Prikaži lozinku' : 'Sakrij lozinku',
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: _isLockedOut || isAppLoading
                    ? null
                    : () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (_) => _isLockedOut || isAppLoading ? null : _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.error_outline,
                          color: Colors.red, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                              color: Colors.red, fontSize: 13, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                  if (_isUnconfirmedEmailError) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed:
                            _resendingConfirmation ? null : _resendConfirmation,
                        icon: _resendingConfirmation
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.mark_email_read_outlined,
                                size: 16),
                        label: const Text('Pošalji ponovo aktivacioni email'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isLockedOut || isAppLoading
                  ? null
                  : () async {
                      final email = _email.text.trim();
                      if (email.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Unesite email za reset lozinke')),
                        );
                        return;
                      }
                      try {
                        await context
                            .read<AppState>()
                            .authService
                            .sendPasswordReset(email);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Ukoliko nalog sa ovom adresom postoji, link za reset je poslat na email.',
                            ),
                          ),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(formatAuthError(e)),
                            backgroundColor: Colors.red.shade700,
                          ),
                        );
                      }
                    },
              child: Text(
                'Zaboravljena lozinka?',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: (_isLockedOut || isAppLoading) ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF245938),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: isAppLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(
                    _isLockedOut
                        ? 'Pokušajte ponovo za $_lockoutSeconds s'
                        : 'Prijavi se',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15),
                  ),
          ),
          const SizedBox(height: 12),
          GoogleAuthButton(
            label: 'Nastavi putem Google-a',
            enabled: !_isLockedOut,
            onError: (msg) => setState(() => _error = msg),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'ili',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant.withAlpha(160),
                  ),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 14),

          // Dva privlačna tastera za izbor režima kao gost
          Row(
            children: [
              Expanded(
                child: GuestQuickCard(
                  icon: Icons.cottage_rounded,
                  title: 'Pijaca hrane',
                  subtitle: 'Domaće sa sela',
                  color: const Color(0xFF2E7D32),
                  isLoading: _guestLoading,
                  onTap: () => _guestWithMode(MarketMode.foodMarket),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GuestQuickCard(
                  icon: Icons.campaign_rounded,
                  title: 'Mali oglasi',
                  subtitle: 'Besplatno',
                  color: const Color(0xFFE65100),
                  isLoading: _guestLoading,
                  onTap: () => _guestWithMode(MarketMode.classifieds),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _guestLoading ? null : _guest,
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                visualDensity: VisualDensity.compact,
              ),
              child: _guestLoading
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text(
                      'Pregledaj sajt bez prijave →',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Nemaš nalog?',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              TextButton(
                onPressed: widget.onSwitchToRegister ??
                    () => context.push('/login?tab=register'),
                child: Text('Registruj se',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.primary)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: RichText(
              textAlign: TextAlign.center,
              text: TextSpan(
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withAlpha(179),
                  fontSize: 11,
                ),
                children: [
                  const TextSpan(text: 'Nastavkom prijave prihvatate naše '),
                  TextSpan(
                    text: 'Uslove korišćenja',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () => context.push('/uslovi-koriscenja'),
                  ),
                  const TextSpan(text: ' i '),
                  TextSpan(
                    text: 'Politiku privatnosti',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () => context.push('/politika-privatnosti'),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
