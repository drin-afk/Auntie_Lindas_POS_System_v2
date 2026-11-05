import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cloud_sync_dialog.dart';
import '../domain/auth.dart';
import 'auth_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _userFocus = FocusNode();
  final _passFocus = FocusNode();

  bool _hide = true;
  bool _rememberUser = true;
  bool _capsLockOn = false;
  LoginMode _mode = LoginMode.credentials;
  String _selectedPinUser = 'claire';
  String _pinBuffer = '';
  String? _inlineError;
  String? _usernameAuthError;
  String? _passwordAuthError;

  @override
  void initState() {
    super.initState();
    final remembered = ref.read(authSecurityProvider).rememberedUsername;
    if (remembered.isNotEmpty) {
      _user.text = remembered;
      _selectedPinUser = remembered;
    }
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  bool _handleKeyEvent(KeyEvent event) {
    final caps = HardwareKeyboard.instance.lockModesEnabled
        .contains(KeyboardLockMode.capsLock);
    if (caps != _capsLockOn && mounted) {
      setState(() => _capsLockOn = caps);
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _user.dispose();
    _pass.dispose();
    _userFocus.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  void _submitCredentials() {
    FocusScope.of(context).unfocus();
    setState(() {
      _inlineError = null;
      _usernameAuthError = null;
      _passwordAuthError = null;
    });
    if (!_form.currentState!.validate()) return;
    ref.read(authControllerProvider.notifier).signIn(
          _user.text,
          _pass.text,
          rememberUsername: _rememberUser,
        );
  }

  void _onPinDigit(String digit) {
    final sec = ref.read(authSecurityProvider);
    if (sec.isLockedOut()) return;
    if (_pinBuffer.length >= 4) return;

    setState(() {
      _inlineError = null;
      _pinBuffer += digit;
    });

    if (_pinBuffer.length == 4) {
      final pinToSubmit = _pinBuffer;
      ref.read(authControllerProvider.notifier).signInWithPin(
            _selectedPinUser,
            pinToSubmit,
            rememberUsername: _rememberUser,
          );
    }
  }

  void _onPinBackspace() {
    if (_pinBuffer.isEmpty) return;
    setState(() {
      _inlineError = null;
      _pinBuffer = _pinBuffer.substring(0, _pinBuffer.length - 1);
    });
  }

  void _onPinClear() {
    setState(() {
      _inlineError = null;
      _pinBuffer = '';
    });
  }

  Future<void> _showSupervisorUnlockDialog() async {
    final unlocked = await showDialog<bool>(
      context: context,
      builder: (_) => const _SupervisorUnlockDialog(),
    );
    if (unlocked == true && mounted) {
      setState(() {
        _inlineError = null;
        _usernameAuthError = null;
        _passwordAuthError = null;
        _pinBuffer = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Terminal unlocked by supervisor.'),
        ),
      );
    }
  }

  void _showAuditAndDemoSheet() {
    final sec = ref.read(authSecurityProvider);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_user, color: AppColors.maroon),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'POS Security & Staff Access Reference',
                      style: GoogleFonts.leagueSpartan(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppColors.maroon,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Text(
                'Tap any role below to auto-fill credentials for testing, or view recent security audit logs.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _QuickFillCard(
                    role: 'Cashier',
                    user: 'claire',
                    pass: 'password123',
                    pin: '1234',
                    onSelect: () {
                      setState(() {
                        _user.text = 'claire';
                        _pass.text = 'password123';
                        _selectedPinUser = 'claire';
                        _inlineError = null;
                        _usernameAuthError = null;
                        _passwordAuthError = null;
                      });
                      Navigator.pop(ctx);
                    },
                  ),
                  _QuickFillCard(
                    role: 'Manager',
                    user: 'manager',
                    pass: 'manager123',
                    pin: '5678',
                    onSelect: () {
                      setState(() {
                        _user.text = 'manager';
                        _pass.text = 'manager123';
                        _selectedPinUser = 'manager';
                        _inlineError = null;
                        _usernameAuthError = null;
                        _passwordAuthError = null;
                      });
                      Navigator.pop(ctx);
                    },
                  ),
                  _QuickFillCard(
                    role: 'Admin',
                    user: 'admin',
                    pass: 'admin123',
                    pin: '9999',
                    onSelect: () {
                      setState(() {
                        _user.text = 'admin';
                        _pass.text = 'admin123';
                        _selectedPinUser = 'admin';
                        _inlineError = null;
                        _usernameAuthError = null;
                        _passwordAuthError = null;
                      });
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Recent Security Audit Trail',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 6),
              if (sec.auditLog.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No authentication events recorded in this session yet.',
                    style: TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                )
              else
                for (final item in sec.auditLog.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          item.eventType == AuthAuditEventType.loginSuccess
                              ? Icons.check_circle_outline
                              : item.eventType ==
                                      AuthAuditEventType.accountLockedOut
                                  ? Icons.lock_clock
                                  : Icons.warning_amber_rounded,
                          size: 18,
                          color:
                              item.eventType == AuthAuditEventType.loginSuccess
                                  ? const Color(0xFF4F6B12)
                                  : const Color(0xFFA52A2A),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '[${item.username}] ${item.message}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppUser?>>(authControllerProvider, (_, next) {
      next.whenOrNull(
        data: (u) {
          if (u != null) {
            _pass.clear();
            _pinBuffer = '';
            _inlineError = null;
            _usernameAuthError = null;
            _passwordAuthError = null;
            context.go(u.role.defaultHomeRoute);
          }
        },
        error: (e, _) {
          setState(() {
            _pinBuffer = '';
            if (e is AuthException) {
              _inlineError = e.message;
              _usernameAuthError = e.field == AuthErrorField.username
                  ? (e.fieldError ?? e.message)
                  : null;
              _passwordAuthError = e.field == AuthErrorField.password
                  ? (e.fieldError ?? e.message)
                  : null;
            } else {
              _inlineError = 'Authentication failed. Please try again.';
              _usernameAuthError = null;
              _passwordAuthError = null;
            }
          });
        },
      );
    });

    final loading = ref.watch(authControllerProvider).isLoading;
    final security = ref.watch(authSecurityProvider);
    final isLocked = security.isLockedOut();
    final lockSeconds = security.remainingLockoutSeconds();
    final staffList = ref
        .watch(staffUsersProvider)
        .where((u) => u.active && u.pinEnabled)
        .toList();
    if (staffList.isNotEmpty &&
        !staffList.any((u) => u.username == _selectedPinUser)) {
      _selectedPinUser = staffList.first.username;
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/bg.jpg'),
            fit: BoxFit.cover,
          ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFD9A06B), Color(0xFFB8733F), Color(0xFF8A4B2A)],
          ),
        ),
        child: Container(
          color: const Color(0xFF5A3510).withValues(alpha: 0.42),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isPhone = constraints.maxWidth < 560;
                return Column(
                  children: [
                    // Top POS Terminal Status Bar
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isPhone ? 12 : 24,
                        vertical: isPhone ? 8 : 12,
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.point_of_sale,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  security.terminalId,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF8CD790),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isPhone
                                      ? 'Offline-Ready'
                                      : 'Offline-Ready • Encrypted Auth',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          CloudSyncStatusPill(compact: isPhone),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor:
                                  Colors.black.withValues(alpha: 0.35),
                              padding: EdgeInsets.symmetric(
                                horizontal: isPhone ? 10 : 14,
                                vertical: 8,
                              ),
                            ),
                            onPressed: _showAuditAndDemoSheet,
                            icon: const Icon(Icons.shield_outlined, size: 17),
                            label: Text(
                              isPhone
                                  ? 'Staff Demo'
                                  : 'Staff Demo & Security Log',
                              style: TextStyle(fontSize: isPhone ? 12 : 14),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Main Login Card
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: isPhone ? 14 : 24,
                            vertical: 10,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Container(
                              padding: EdgeInsets.fromLTRB(
                                isPhone ? 20 : 32,
                                isPhone ? 22 : 28,
                                isPhone ? 20 : 32,
                                isPhone ? 22 : 32,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .90),
                                borderRadius:
                                    BorderRadius.circular(isPhone ? 26 : 32),
                                border: Border.all(
                                  color: AppColors.maroon,
                                  width: .9,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 24,
                                    offset: Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: isPhone ? 38 : 46,
                                    backgroundColor: Colors.white,
                                    backgroundImage: const AssetImage(
                                      'assets/images/logo.png',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Auntie Linda’s Bakeshop',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.leagueSpartan(
                                      fontSize: isPhone ? 28 : 32,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.maroon,
                                    ),
                                  ),
                              const Text(
                                'Point of Sale & Inventory System',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 18),

                              // Mode Switcher: Password vs Quick PIN
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFE3D7),
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: Row(
                                  children: [
                                    for (final m in LoginMode.values)
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: loading
                                              ? null
                                              : () => setState(() {
                                                    _mode = m;
                                                    _inlineError = null;
                                                    _usernameAuthError = null;
                                                    _passwordAuthError = null;
                                                    _pinBuffer = '';
                                                  }),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 9,
                                              horizontal: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _mode == m
                                                  ? AppColors.maroon
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    m == LoginMode.credentials
                                                        ? Icons.password_rounded
                                                        : Icons.dialpad_rounded,
                                                    size: 16,
                                                    color: _mode == m
                                                        ? Colors.white
                                                        : AppColors.maroon,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    m.label,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: _mode == m
                                                          ? Colors.white
                                                          : AppColors.maroon,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),

                              // Lockout Banner
                              if (isLocked)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 16),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFDECEA),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: const Color(0xFFA52A2A),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.lock_clock,
                                            color: Color(0xFFA52A2A),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              'Terminal Locked — Retry in ${lockSeconds}s',
                                              style: const TextStyle(
                                                color: Color(0xFFA52A2A),
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'Temporarily locked after 5 failed authentication attempts to protect against unauthorized access.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton.icon(
                                          onPressed:
                                              _showSupervisorUnlockDialog,
                                          icon: const Icon(
                                            Icons.key_rounded,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Supervisor Override',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else if (_inlineError != null)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 16),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFDECEA),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: const Color(0xFFA52A2A)
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.error_outline,
                                        color: Color(0xFFA52A2A),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _inlineError!,
                                          style: const TextStyle(
                                            color: Color(0xFFA52A2A),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                              if (_mode == LoginMode.credentials)
                                _buildCredentialsForm(loading, isLocked)
                              else
                                _buildQuickPinPad(staffList, loading, isLocked),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCredentialsForm(bool loading, bool isLocked) {
    return Form(
      key: _form,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Username',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _user,
              focusNode: _userFocus,
              enabled: !loading && !isLocked,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9._\-]')),
                LengthLimitingTextInputFormatter(32),
              ],
              decoration: InputDecoration(
                hintText: 'e.g. claire or admin',
                errorText: _usernameAuthError,
                prefixIcon: const Icon(Icons.person_outline),
                suffixIcon: _user.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear username',
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => setState(() {
                          _user.clear();
                          _usernameAuthError = null;
                          _inlineError = null;
                        }),
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {
                if (_usernameAuthError != null) _usernameAuthError = null;
                if (_inlineError != null) _inlineError = null;
              }),
              onFieldSubmitted: (_) => _passFocus.requestFocus(),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter your username';
                }
                if (AuthController.sanitizeUsername(v) == null) {
                  return 'Invalid characters in username';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text(
                  'Password',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (_capsLockOn)
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.keyboard_capslock,
                        size: 15,
                        color: Color(0xFFE08A1E),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Caps Lock is ON',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE08A1E),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _pass,
              focusNode: _passFocus,
              enabled: !loading && !isLocked,
              obscureText: _hide,
              autofillHints: const [AutofillHints.password],
              onChanged: (_) {
                if (_passwordAuthError != null || _inlineError != null) {
                  setState(() {
                    _passwordAuthError = null;
                    _inlineError = null;
                  });
                }
              },
              onFieldSubmitted: (_) => _submitCredentials(),
              validator: (v) {
                if (v == null || v.isEmpty) {
                  return 'Enter your password';
                }
                if (v.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
              decoration: InputDecoration(
                hintText: 'Enter password',
                errorText: _passwordAuthError,
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _hide ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _hide
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Checkbox(
                  value: _rememberUser,
                  activeColor: AppColors.maroon,
                  onChanged: loading || isLocked
                      ? null
                      : (v) => setState(() => _rememberUser = v ?? true),
                ),
                const Expanded(
                  child: Text(
                    'Remember cashier username on this terminal',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: (loading || isLocked) ? null : _submitCredentials,
              child: loading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Login'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickPinPad(
    List<AppUser> staffList,
    bool loading,
    bool isLocked,
  ) {
    final selectedStaff = staffList.firstWhere(
      (s) => s.username == _selectedPinUser,
      orElse: () => staffList.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text(
          'SELECT STAFF PROFILE',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 1.1,
            color: AppColors.maroon,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          runAlignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final staff in staffList)
              _StaffProfileBadge(
                staff: staff,
                selected: _selectedPinUser == staff.username,
                enabled: !loading && !isLocked,
                onTap: () => setState(() {
                  _selectedPinUser = staff.username;
                  _pinBuffer = '';
                  _inlineError = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Enter 4-digit PIN for ${selectedStaff.displayName}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black54,
          ),
        ),
        const SizedBox(height: 10),
        // 4-Digit PIN Indicator Dots
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (index) {
            final filled = index < _pinBuffer.length;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              margin: const EdgeInsets.symmetric(horizontal: 10),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: filled ? AppColors.maroon : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.maroon, width: 2),
              ),
            );
          }),
        ),
        const SizedBox(height: 16),
        // Touch-Friendly Numeric Keypad
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.1,
          children: [
            for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
              _PinKeyButton(
                label: d,
                enabled: !loading && !isLocked,
                onTap: () => _onPinDigit(d),
              ),
            _PinKeyButton(
              label: 'CLR',
              enabled: !loading && !isLocked && _pinBuffer.isNotEmpty,
              onTap: _onPinClear,
              isAction: true,
            ),
            _PinKeyButton(
              label: '0',
              enabled: !loading && !isLocked,
              onTap: () => _onPinDigit('0'),
            ),
            _PinKeyButton(
              icon: Icons.backspace_outlined,
              enabled: !loading && !isLocked && _pinBuffer.isNotEmpty,
              onTap: _onPinBackspace,
              isAction: true,
            ),
          ],
        ),
      ],
    );
  }
}

class _StaffProfileBadge extends StatelessWidget {
  const _StaffProfileBadge({
    required this.staff,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final AppUser staff;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  IconData get _roleIcon => switch (staff.role) {
        UserRole.admin => Icons.verified_user_rounded,
        UserRole.manager => Icons.manage_accounts_rounded,
        UserRole.cashier => Icons.point_of_sale_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.maroon : const Color(0xFFF9F5F1);
    final border =
        selected ? AppColors.maroon : AppColors.maroon.withValues(alpha: 0.22);
    final nameColor = selected ? Colors.white : const Color(0xFF3E2424);
    final roleBg = selected
        ? Colors.white.withValues(alpha: 0.18)
        : const Color(0xFFEBD9C8);
    final roleFg = selected ? Colors.white : AppColors.brown;

    return AnimatedScale(
      scale: selected ? 1.02 : 1.0,
      duration: const Duration(milliseconds: 140),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        elevation: selected ? 3 : 0,
        shadowColor: Colors.black26,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: MediaQuery.sizeOf(context).width < 420 ? 96 : 126,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border, width: selected ? 1.8 : 1.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: selected
                      ? AppColors.orange
                      : AppColors.maroon.withValues(alpha: 0.10),
                  child: Icon(
                    _roleIcon,
                    size: 18,
                    color: selected ? Colors.white : AppColors.maroon,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  staff.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: nameColor,
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: roleBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    staff.role.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: roleFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PinKeyButton extends StatelessWidget {
  const _PinKeyButton({
    this.label,
    this.icon,
    required this.enabled,
    required this.onTap,
    this.isAction = false,
  });

  final String? label;
  final IconData? icon;
  final bool enabled;
  final VoidCallback onTap;
  final bool isAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isAction ? const Color(0xFFEFE3D7) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: enabled ? 1 : 0,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.black12),
          ),
          alignment: Alignment.center,
          child: icon != null
              ? Icon(
                  icon,
                  color: enabled ? AppColors.maroon : Colors.black26,
                  size: 22,
                )
              : Text(
                  label ?? '',
                  style: TextStyle(
                    fontSize: isAction ? 14 : 22,
                    fontWeight: FontWeight.w800,
                    color: enabled ? AppColors.maroon : Colors.black26,
                  ),
                ),
        ),
      ),
    );
  }
}

class _QuickFillCard extends StatelessWidget {
  const _QuickFillCard({
    required this.role,
    required this.user,
    required this.pass,
    required this.pin,
    required this.onSelect,
  });

  final String role;
  final String user;
  final String pass;
  final String pin;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF6EFEA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.maroon.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              role,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.maroon,
                fontSize: 14,
              ),
            ),
            Text(
              'User: $user • Pass: $pass',
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
            Text(
              'Quick PIN: $pin',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupervisorUnlockDialog extends ConsumerStatefulWidget {
  const _SupervisorUnlockDialog();

  @override
  ConsumerState<_SupervisorUnlockDialog> createState() =>
      _SupervisorUnlockDialogState();
}

class _SupervisorUnlockDialogState
    extends ConsumerState<_SupervisorUnlockDialog> {
  final TextEditingController _supervisorCtrl =
      TextEditingController(text: 'admin');
  final TextEditingController _pinCtrl = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _supervisorCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _submitUnlock() {
    FocusScope.of(context).unfocus();
    final ok = ref
        .read(authControllerProvider.notifier)
        .unlockTerminalWithSupervisorPin(
          _supervisorCtrl.text,
          _pinCtrl.text,
        );
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _err = 'Invalid supervisor credentials or insufficient role.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.admin_panel_settings, color: AppColors.maroon),
          SizedBox(width: 10),
          Flexible(child: Text('Supervisor Lockout Override')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter a Manager or Admin username and 4-digit PIN to immediately unlock this POS terminal.',
                style: TextStyle(fontSize: 14, color: Colors.black87),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _supervisorCtrl,
                onChanged: (_) {
                  if (_err != null) setState(() => _err = null);
                },
                decoration: const InputDecoration(
                  labelText: 'Supervisor Username',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) {
                  if (_err != null) setState(() => _err = null);
                },
                onSubmitted: (_) => _submitUnlock(),
                decoration: const InputDecoration(
                  labelText: 'Supervisor 4-Digit PIN',
                  prefixIcon: Icon(Icons.pin_outlined),
                  counterText: '',
                ),
              ),
              if (_err != null) ...[
                const SizedBox(height: 8),
                Text(
                  _err!,
                  style: const TextStyle(
                    color: Color(0xFFA52A2A),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(140, 44),
          ),
          onPressed: _submitUnlock,
          child: const Text('Unlock Terminal'),
        ),
      ],
    );
  }
}
