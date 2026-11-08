import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/security/password_hasher.dart';
import '../domain/auth.dart';

class AuthSecurityNotifier extends StateNotifier<AuthSecurityStatus> {
  AuthSecurityNotifier()
      : super(
          AuthSecurityStatus(
            auditLog: _buildInitialAuditEntries(),
          ),
        );

  static List<AuthAuditEntry> _buildInitialAuditEntries() {
    final now = DateTime.now();
    return [
      AuthAuditEntry(
        id: 'aud-seed-3',
        timestamp: now.subtract(const Duration(minutes: 42)),
        eventType: AuthAuditEventType.loginSuccess,
        username: 'claire',
        terminalId: 'POS-TERM-01',
        role: UserRole.cashier,
        message: 'Signed in via Quick PIN (Cashier • CSH-001).',
      ),
      AuthAuditEntry(
        id: 'aud-seed-2',
        timestamp: now.subtract(const Duration(hours: 2, minutes: 15)),
        eventType: AuthAuditEventType.loginSuccess,
        username: 'manager',
        terminalId: 'POS-TERM-01',
        role: UserRole.manager,
        message:
            'Signed in via Username & Password (Manager • MGR-001).',
      ),
      AuthAuditEntry(
        id: 'aud-seed-1',
        timestamp: now.subtract(const Duration(hours: 5, minutes: 10)),
        eventType: AuthAuditEventType.userUpdated,
        username: 'linda',
        terminalId: 'POS-TERM-01',
        role: UserRole.admin,
        message:
            'Verified morning shift roster & Quick PIN access for POS-TERM-01.',
      ),
    ];
  }

  void updateState(AuthSecurityStatus newState) {
    state = newState;
  }
}

final authSecurityProvider =
    StateNotifierProvider<AuthSecurityNotifier, AuthSecurityStatus>(
  (_) => AuthSecurityNotifier(),
);

class StaffUsersNotifier extends StateNotifier<List<AppUser>> {
  StaffUsersNotifier(super.initialUsers);

  void setUsers(List<AppUser> users) {
    state = List<AppUser>.unmodifiable(users);
  }
}

class StaffAccountsNotifier extends StateNotifier<List<StoredStaffAccount>> {
  StaffAccountsNotifier(super.initialAccounts);

  void setAccounts(List<StoredStaffAccount> accounts) {
    state = List<StoredStaffAccount>.unmodifiable(accounts);
  }
}

class AuthController extends StateNotifier<AsyncValue<AppUser?>> {
  AuthController(
    this._security, [
    this._usersNotifier,
    this._accountsNotifier,
  ])  : _accounts = Map<String, StoredStaffAccount>.from(_seedAccounts),
        super(const AsyncData(null));

  final AuthSecurityNotifier _security;
  final StaffUsersNotifier? _usersNotifier;
  final StaffAccountsNotifier? _accountsNotifier;
  final Map<String, StoredStaffAccount> _accounts;
  Timer? _lockoutTimer;

  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(seconds: 30);
  static const Duration sessionDuration = Duration(hours: 8);

  // Salted HMAC-SHA256 credential records initialized once at startup (no plaintext comparison).
  static final Map<String, StoredStaffAccount> _seedAccounts =
      _buildSeedAccounts();

  static Map<String, StoredStaffAccount> _buildSeedAccounts() {
    StoredStaffAccount make({
      required AppUser user,
      required String salt,
      required String initialPassword,
      required String initialPin,
    }) {
      return StoredStaffAccount(
        user: user,
        salt: salt,
        passwordHash: PasswordHasher.hashSecret(initialPassword, salt: salt),
        pinHash: PasswordHasher.hashSecret(initialPin, salt: '$salt::pin'),
        updatedAt: user.createdAt ?? DateTime(2026, 1, 10, 8, 0),
      );
    }

    return {
      'linda': make(
        user: AppUser(
          id: 'u-admin-2',
          username: 'linda',
          displayName: 'Auntie Linda',
          role: UserRole.admin,
          employeeCode: 'ADM-001',
          contactNo: '0917-888-0101',
          email: 'linda@auntielindas.ph',
          shiftSchedule: 'Full Day / Owner-Executive',
          notes: 'Bakeshop founder & primary system administrator.',
          createdAt: DateTime(2026, 1, 10, 8, 0),
          lastLoginAt: DateTime(2026, 10, 24, 7, 30),
          lastLoginMode: LoginMode.credentials,
        ),
        salt: 's-linda-1a9d',
        initialPassword: 'linda123',
        initialPin: '0000',
      ),
      'admin': make(
        user: AppUser(
          id: 'u-admin-1',
          username: 'admin',
          displayName: 'System Admin',
          role: UserRole.admin,
          employeeCode: 'ADM-002',
          contactNo: '0917-888-0102',
          email: 'admin@auntielindas.ph',
          shiftSchedule: 'Full Day / Flexible',
          notes: 'IT & POS system configuration administrator.',
          createdAt: DateTime(2026, 1, 15, 9, 0),
          lastLoginAt: DateTime(2026, 10, 24, 8, 15),
          lastLoginMode: LoginMode.quickPin,
        ),
        salt: 's-admin-3e5f',
        initialPassword: 'admin123',
        initialPin: '9999',
      ),
      'manager': make(
        user: AppUser(
          id: 'u-manager-1',
          username: 'manager',
          displayName: 'Marco',
          role: UserRole.manager,
          employeeCode: 'MGR-001',
          contactNo: '0917-555-0201',
          email: 'marco.mgr@auntielindas.ph',
          shiftSchedule: 'Morning Shift (6:00 AM – 2:00 PM)',
          notes:
              'Store manager overseeing FIFO bakes, voids, refunds, and daily settlement.',
          createdAt: DateTime(2026, 2, 1, 8, 30),
          lastLoginAt: DateTime(2026, 10, 24, 9, 45),
          lastLoginMode: LoginMode.credentials,
        ),
        salt: 's-manager-7d8e',
        initialPassword: 'manager123',
        initialPin: '5678',
      ),
      'claire': make(
        user: AppUser(
          id: 'u-cashier-1',
          username: 'claire',
          displayName: 'Claire',
          role: UserRole.cashier,
          employeeCode: 'CSH-001',
          contactNo: '0917-333-0301',
          email: 'claire@auntielindas.ph',
          shiftSchedule: 'Morning Shift (6:00 AM – 2:00 PM)',
          notes: 'Lead front-counter cashier & custom cake order specialist.',
          createdAt: DateTime(2026, 3, 12, 7, 45),
          lastLoginAt: DateTime(2026, 10, 24, 10, 20),
          lastLoginMode: LoginMode.quickPin,
        ),
        salt: 's-claire-9f2a',
        initialPassword: 'password123',
        initialPin: '1234',
      ),
      'cashier': make(
        user: AppUser(
          id: 'u-cashier-2',
          username: 'cashier',
          displayName: 'Cashier 1',
          role: UserRole.cashier,
          employeeCode: 'CSH-002',
          contactNo: '0917-333-0302',
          email: 'cashier1@auntielindas.ph',
          shiftSchedule: 'Afternoon Shift (2:00 PM – 10:00 PM)',
          notes: 'Afternoon & closing shift POS counter cashier.',
          createdAt: DateTime(2026, 4, 5, 13, 30),
          lastLoginAt: DateTime(2026, 10, 23, 21, 50),
          lastLoginMode: LoginMode.quickPin,
        ),
        salt: 's-cashier-4b1c',
        initialPassword: 'cashier123',
        initialPin: '2222',
      ),
    };
  }

  void _syncUsersNotifier() {
    _usersNotifier?.setUsers(allUsers);
    _accountsNotifier?.setAccounts(exportStaffAccounts());
  }

  /// Returns all stored staff account records (including salted credential hashes) for persistence & sync.
  List<StoredStaffAccount> exportStaffAccounts() =>
      _accounts.values.toList(growable: false);

  /// Hydrates staff accounts and optional security audit logs from local disk or cloud sync.
  void hydrateStaffAccounts(
    List<StoredStaffAccount> accounts, {
    List<AuthAuditEntry>? auditLog,
  }) {
    if (accounts.isNotEmpty) {
      final hasActiveAdmin = accounts.any(
        (a) => a.user.active && a.user.role == UserRole.admin,
      );
      if (hasActiveAdmin) {
        _accounts.clear();
        for (final acc in accounts) {
          final key = sanitizeUsername(acc.user.username) ?? acc.user.username;
          if (key.isNotEmpty) {
            _accounts[key] = acc;
          }
        }
        _syncUsersNotifier();
      }
    }
    if (auditLog != null && auditLog.isNotEmpty) {
      _security.updateState(
        _security.state.copyWith(
          auditLog: List<AuthAuditEntry>.unmodifiable(auditLog.take(60)),
        ),
      );
    }
  }

  /// Returns all staff accounts (both active and inactive).
  List<AppUser> get allUsers =>
      _accounts.values.map((r) => r.user).toList(growable: false);

  /// Returns the list of active staff profiles with Quick PIN enabled for quick terminal selection.
  List<AppUser> get staffProfiles => _accounts.values
      .map((r) => r.user)
      .where((u) => u.active && u.pinEnabled)
      .toList();

  /// Generates the next sequential employee code for a given [role] (e.g., `CSH-003`).
  String nextEmployeeCodeForRole(UserRole role) {
    final prefix = role.codePrefix;
    var maxNum = 0;
    for (final record in _accounts.values) {
      final code = record.user.employeeCode.toUpperCase();
      if (code.startsWith('$prefix-')) {
        final numPart = int.tryParse(code.substring(prefix.length + 1));
        if (numPart != null && numPart > maxNum) {
          maxNum = numPart;
        }
      }
    }
    return '$prefix-${(maxNum + 1).toString().padLeft(3, '0')}';
  }

  static String? sanitizeUsername(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 32) return null;
    if (!RegExp(r'^[a-z0-9._-]+$').hasMatch(trimmed)) return null;
    return trimmed;
  }

  void _recordAudit({
    required AuthAuditEventType type,
    required String username,
    required String message,
    UserRole? role,
  }) {
    final current = _security.state;
    final entry = AuthAuditEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      timestamp: DateTime.now(),
      eventType: type,
      username: username.isEmpty ? 'unknown' : username,
      terminalId: current.terminalId,
      message: message,
      role: role,
    );
    _security.updateState(
      current.copyWith(
        auditLog: [entry, ...current.auditLog.take(49)],
      ),
    );
  }

  void _startLockoutCountdown(DateTime until) {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final now = DateTime.now();
      if (now.isAfter(until)) {
        timer.cancel();
        _security.updateState(
          _security.state.copyWith(
            failedAttempts: 0,
            clearLockout: true,
          ),
        );
      } else {
        // Trigger listener refresh for live countdown UI
        _security.updateState(_security.state.copyWith());
      }
    });
  }

  AuthException _handleFailedAttempt(
    String username,
    String reason, {
    AuthErrorField field = AuthErrorField.general,
    String? fieldError,
  }) {
    final current = _security.state;
    final nextFailures = current.failedAttempts + 1;

    if (nextFailures >= current.maxAttempts) {
      final lockUntil = DateTime.now().add(lockoutDuration);
      _security.updateState(
        current.copyWith(
          failedAttempts: nextFailures,
          lockedUntil: lockUntil,
        ),
      );
      _startLockoutCountdown(lockUntil);
      _recordAudit(
        type: AuthAuditEventType.accountLockedOut,
        username: username,
        message:
            'Terminal locked for ${lockoutDuration.inSeconds}s after $nextFailures failed attempts.',
      );
      return AuthException(
        'Too many failed attempts. Terminal locked for ${lockoutDuration.inSeconds} seconds.',
        remainingAttempts: 0,
        lockoutSeconds: lockoutDuration.inSeconds,
        field: field,
        fieldError: fieldError,
      );
    }

    final remaining = current.maxAttempts - nextFailures;
    _security.updateState(
      current.copyWith(failedAttempts: nextFailures),
    );
    _recordAudit(
      type: AuthAuditEventType.loginFailed,
      username: username,
      message: '$reason ($remaining attempt${remaining == 1 ? '' : 's'} left)',
    );
    return AuthException(
      '$reason ($remaining attempt${remaining == 1 ? '' : 's'} remaining)',
      remainingAttempts: remaining,
      field: field,
      fieldError: fieldError ?? reason,
    );
  }

  /// Authenticates a staff member using Username & Password.
  ///
  /// CS Note (Security & Finite State Machine):
  /// 1. Checks the Brute-Force Lockout FSM (`sec.isLockedOut()`).
  /// 2. Sanitizes username input via regex whitelist (`^[a-z0-9._-]+$`).
  /// 3. Executes dummy HMAC-SHA256 verification even when a username does not exist
  ///    to prevent timing-based username enumeration attacks.
  /// 4. Transitions terminal state to `lockedUntil` after 5 consecutive failures.
  Future<void> signIn(
    String username,
    String password, {
    bool rememberUsername = true,
  }) async {
    if (state.isLoading) return; // Duplicate-submission guard

    // Step 1: Check if the terminal is currently in the Locked-Out state.
    final sec = _security.state;
    if (sec.isLockedOut()) {
      final secs = sec.remainingLockoutSeconds();
      state = AsyncError(
        AuthException(
          'Terminal is locked due to failed attempts. Try again in ${secs}s.',
          remainingAttempts: 0,
          lockoutSeconds: secs,
        ),
        StackTrace.current,
      );
      return;
    }

    // Step 2: Sanitize and validate username format and minimum password length.
    final cleanUser = sanitizeUsername(username);
    if (cleanUser == null) {
      state = AsyncError(
        const AuthException(
          'Enter a valid username (letters, numbers, ".", "_", or "-").',
          field: AuthErrorField.username,
          fieldError: 'Enter a valid username',
        ),
        StackTrace.current,
      );
      return;
    }

    if (password.isEmpty || password.length < 6) {
      state = AsyncError(
        const AuthException(
          'Password must be at least 6 characters.',
          field: AuthErrorField.password,
          fieldError: 'Password must be at least 6 characters',
        ),
        StackTrace.current,
      );
      return;
    }

    state = const AsyncLoading();

    final record = _accounts[cleanUser];
    // Always run hash verification even if account is missing to prevent username enumeration timing leaks
    final dummySalt = record?.salt ?? 's-dummy-constant-time';
    final expectedHash = record?.passwordHash ??
        '0000000000000000000000000000000000000000000000000000000000000000';
    final verified = PasswordHasher.verifySecret(
      password,
      salt: dummySalt,
      expectedHexHash: expectedHash,
    );

    if (record == null) {
      final err = _handleFailedAttempt(
        cleanUser,
        'Account "$cleanUser" not found. Please check your username.',
        field: AuthErrorField.username,
        fieldError: 'Incorrect username — account not found',
      );
      state = AsyncError(err, StackTrace.current);
      return;
    }

    if (!verified) {
      final err = _handleFailedAttempt(
        cleanUser,
        'Incorrect password for "$cleanUser". Please try again.',
        field: AuthErrorField.password,
        fieldError: 'Incorrect password — please try again',
      );
      state = AsyncError(err, StackTrace.current);
      return;
    }

    if (!record.user.active) {
      _recordAudit(
        type: AuthAuditEventType.loginFailed,
        username: cleanUser,
        message: 'Inactive account sign-in blocked.',
        role: record.user.role,
      );
      state = AsyncError(
        const AuthException(
          'This employee account is inactive. Contact an Administrator.',
        ),
        StackTrace.current,
      );
      return;
    }

    _completeSignIn(
      record.user,
      mode: LoginMode.credentials,
      rememberUsername: rememberUsername,
    );
  }

  Future<void> signInWithPin(
    String username,
    String pin, {
    bool rememberUsername = true,
  }) async {
    if (state.isLoading) return;

    final sec = _security.state;
    if (sec.isLockedOut()) {
      final secs = sec.remainingLockoutSeconds();
      state = AsyncError(
        AuthException(
          'Terminal is locked due to failed attempts. Try again in ${secs}s.',
          remainingAttempts: 0,
          lockoutSeconds: secs,
        ),
        StackTrace.current,
      );
      return;
    }

    final cleanUser = sanitizeUsername(username);
    if (cleanUser == null) {
      state = AsyncError(
        const AuthException('Select a staff profile first.'),
        StackTrace.current,
      );
      return;
    }

    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      state = AsyncError(
        const AuthException('Enter a 4-digit numeric PIN.'),
        StackTrace.current,
      );
      return;
    }

    state = const AsyncLoading();

    final record = _accounts[cleanUser];
    final dummySalt = '${record?.salt ?? 's-dummy'}::pin';
    final expectedHash = record?.pinHash ??
        '0000000000000000000000000000000000000000000000000000000000000000';
    final verified = PasswordHasher.verifySecret(
      pin,
      salt: dummySalt,
      expectedHexHash: expectedHash,
    );

    if (record == null || !verified) {
      final err = _handleFailedAttempt(
        cleanUser,
        'Incorrect 4-digit PIN for ${record?.user.displayName ?? cleanUser}.',
        field: AuthErrorField.pin,
        fieldError: 'Incorrect 4-digit PIN',
      );
      state = AsyncError(err, StackTrace.current);
      return;
    }

    if (!record.user.active) {
      state = AsyncError(
        const AuthException('This employee account is inactive.'),
        StackTrace.current,
      );
      return;
    }

    if (!record.user.pinEnabled) {
      state = AsyncError(
        const AuthException(
          'Quick PIN sign-in is disabled for this account. Please use Username & Password.',
        ),
        StackTrace.current,
      );
      return;
    }

    _completeSignIn(
      record.user,
      mode: LoginMode.quickPin,
      rememberUsername: rememberUsername,
    );
  }

  void _completeSignIn(
    AppUser user, {
    required LoginMode mode,
    required bool rememberUsername,
  }) {
    _lockoutTimer?.cancel();
    final now = DateTime.now();
    final updatedUser = user.copyWith(
      lastLoginAt: now,
      lastLoginMode: mode,
    );
    final existingRecord = _accounts[user.username];
    if (existingRecord != null) {
      _accounts[user.username] = existingRecord.copyWith(
        user: updatedUser,
        updatedAt: now,
      );
      _syncUsersNotifier();
    }

    final session = AuthSession(
      token: PasswordHasher.generateSessionToken(),
      user: updatedUser,
      issuedAt: now,
      expiresAt: now.add(sessionDuration),
      terminalId: _security.state.terminalId,
      loginMode: mode,
    );

    _security.updateState(
      _security.state.copyWith(
        failedAttempts: 0,
        clearLockout: true,
        activeSession: session,
        rememberedUsername: rememberUsername ? updatedUser.username : '',
      ),
    );

    _recordAudit(
      type: AuthAuditEventType.loginSuccess,
      username: updatedUser.username,
      role: updatedUser.role,
      message:
          'Signed in via ${mode.label} (${updatedUser.role.label} • ${updatedUser.employeeCode}).',
    );

    state = AsyncData(updatedUser);
  }

  /// Allows a Manager or Administrator to unlock a locked POS terminal immediately.
  bool unlockTerminalWithSupervisorPin(String supervisorUsername, String pin) {
    final cleanUser = sanitizeUsername(supervisorUsername);
    if (cleanUser == null) return false;
    final record = _accounts[cleanUser];
    if (record == null ||
        !record.user.can(Permission.authorizeLockoutOverride)) {
      return false;
    }
    final verified = PasswordHasher.verifySecret(
      pin,
      salt: '${record.salt}::pin',
      expectedHexHash: record.pinHash,
    );
    if (!verified) return false;

    _lockoutTimer?.cancel();
    _security.updateState(
      _security.state.copyWith(
        failedAttempts: 0,
        clearLockout: true,
      ),
    );
    _recordAudit(
      type: AuthAuditEventType.loginSuccess,
      username: record.user.username,
      role: record.user.role,
      message: 'Supervisor override cleared terminal lockout.',
    );
    state = const AsyncData(null);
    return true;
  }

  /// Clears any terminal lockout or failed login attempts from the Admin Security Panel.
  void clearLockoutAndResetFailures({String performedBy = 'Admin'}) {
    _lockoutTimer?.cancel();
    _security.updateState(
      _security.state.copyWith(
        failedAttempts: 0,
        clearLockout: true,
      ),
    );
    _recordAudit(
      type: AuthAuditEventType.loginSuccess,
      username: performedBy,
      role: UserRole.admin,
      message: 'Terminal failed login counter & lockout reset by $performedBy.',
    );
  }

  int _activeAdminCount({String? excludingUserId}) {
    return _accounts.values
        .where((r) =>
            r.user.active &&
            r.user.role == UserRole.admin &&
            r.user.id != excludingUserId)
        .length;
  }

  MapEntry<String, StoredStaffAccount>? _findRecordById(String userId) {
    for (final entry in _accounts.entries) {
      if (entry.value.user.id == userId) {
        return entry;
      }
    }
    return null;
  }

  /// Creates a new POS staff account with salted HMAC-SHA256 password & PIN hashes.
  AppUser createUser({
    required String displayName,
    required String username,
    required UserRole role,
    required String initialPassword,
    required String initialPin,
    String? employeeCode,
    String contactNo = '',
    String email = '',
    String shiftSchedule = 'Morning Shift (6:00 AM – 2:00 PM)',
    String notes = '',
    bool active = true,
    bool pinEnabled = true,
    Set<Permission>? customPermissions,
    String performedBy = 'Admin',
  }) {
    final cleanName = displayName.trim();
    if (cleanName.isEmpty) {
      throw const AuthException('Display name is required.');
    }

    final cleanUser = sanitizeUsername(username);
    if (cleanUser == null) {
      throw const AuthException(
        'Enter a valid username (letters, numbers, ".", "_", or "-").',
        field: AuthErrorField.username,
      );
    }

    if (_accounts.containsKey(cleanUser)) {
      throw AuthException(
        'Username "$cleanUser" is already taken by another staff member.',
        field: AuthErrorField.username,
      );
    }

    if (initialPassword.length < 6) {
      throw const AuthException(
        'Initial password must be at least 6 characters.',
        field: AuthErrorField.password,
      );
    }

    if (!RegExp(r'^\d{4}$').hasMatch(initialPin)) {
      throw const AuthException(
        'Quick PIN must be an exact 4-digit number.',
        field: AuthErrorField.pin,
      );
    }

    final resolvedCode = (employeeCode == null || employeeCode.trim().isEmpty)
        ? nextEmployeeCodeForRole(role)
        : employeeCode.trim().toUpperCase();

    final duplicateCode = _accounts.values.any(
      (r) => r.user.employeeCode.toUpperCase() == resolvedCode,
    );
    if (duplicateCode) {
      throw AuthException(
        'Employee code "$resolvedCode" is already assigned to another staff member.',
      );
    }

    final now = DateTime.now();
    final salt =
        's-$cleanUser-${now.microsecondsSinceEpoch.toRadixString(16).substring(0, 6)}';
    final newUser = AppUser(
      id: 'u-${role.name}-${now.microsecondsSinceEpoch}',
      username: cleanUser,
      displayName: cleanName,
      role: role,
      employeeCode: resolvedCode,
      active: active,
      contactNo: contactNo.trim(),
      email: email.trim(),
      shiftSchedule: shiftSchedule.trim().isEmpty
          ? 'Morning Shift (6:00 AM – 2:00 PM)'
          : shiftSchedule.trim(),
      notes: notes.trim(),
      pinEnabled: pinEnabled,
      createdAt: now,
      customPermissions: customPermissions,
    );

    _accounts[cleanUser] = StoredStaffAccount(
      user: newUser,
      salt: salt,
      passwordHash: PasswordHasher.hashSecret(initialPassword, salt: salt),
      pinHash: PasswordHasher.hashSecret(initialPin, salt: '$salt::pin'),
      updatedAt: now,
    );

    _syncUsersNotifier();
    _recordAudit(
      type: AuthAuditEventType.userCreated,
      username: cleanUser,
      role: role,
      message:
          'Created staff account "${newUser.displayName}" (${newUser.role.label} • ${newUser.employeeCode}) by $performedBy.',
    );

    return newUser;
  }

  /// Updates an existing staff member's profile, role, shift, contact info, or active status.
  AppUser updateUser({
    required String userId,
    required String displayName,
    required String username,
    required UserRole role,
    required String employeeCode,
    String contactNo = '',
    String email = '',
    String shiftSchedule = 'Morning Shift (6:00 AM – 2:00 PM)',
    String notes = '',
    bool active = true,
    bool pinEnabled = true,
    Set<Permission>? customPermissions,
    bool clearCustomPermissions = false,
    String performedBy = 'Admin',
  }) {
    final existingEntry = _findRecordById(userId);
    if (existingEntry == null) {
      throw const AuthException('Staff account not found.');
    }

    final oldKey = existingEntry.key;
    final oldRecord = existingEntry.value;
    final oldUser = oldRecord.user;

    final cleanName = displayName.trim();
    if (cleanName.isEmpty) {
      throw const AuthException('Display name is required.');
    }

    final cleanUser = sanitizeUsername(username);
    if (cleanUser == null) {
      throw const AuthException(
        'Enter a valid username (letters, numbers, ".", "_", or "-").',
        field: AuthErrorField.username,
      );
    }

    if (cleanUser != oldKey && _accounts.containsKey(cleanUser)) {
      throw AuthException(
        'Username "$cleanUser" is already taken by another staff member.',
        field: AuthErrorField.username,
      );
    }

    final resolvedCode = employeeCode.trim().toUpperCase();
    if (resolvedCode.isEmpty) {
      throw const AuthException('Employee code is required.');
    }
    final duplicateCode = _accounts.values.any(
      (r) =>
          r.user.id != userId &&
          r.user.employeeCode.toUpperCase() == resolvedCode,
    );
    if (duplicateCode) {
      throw AuthException(
        'Employee code "$resolvedCode" is already assigned to another staff member.',
      );
    }

    // Safety guard: prevent locking out the last active Administrator
    if (oldUser.role == UserRole.admin &&
        oldUser.active &&
        (!active || role != UserRole.admin) &&
        _activeAdminCount(excludingUserId: userId) == 0) {
      throw const AuthException(
        'Cannot deactivate or demote the last active Administrator account.',
      );
    }

    // Safety guard: prevent deactivating the currently signed-in account
    final currentSignedIn = state.valueOrNull;
    if (currentSignedIn?.id == userId && !active) {
      throw const AuthException(
        'You cannot suspend your own currently signed-in account.',
      );
    }

    // Reset customPermissions if role changed and no explicit customPermissions passed
    final roleChanged = oldUser.role != role;
    final updatedUser = oldUser.copyWith(
      username: cleanUser,
      displayName: cleanName,
      role: role,
      employeeCode: resolvedCode,
      active: active,
      contactNo: contactNo.trim(),
      email: email.trim(),
      shiftSchedule: shiftSchedule.trim().isEmpty
          ? oldUser.shiftSchedule
          : shiftSchedule.trim(),
      notes: notes.trim(),
      pinEnabled: pinEnabled,
      customPermissions: customPermissions,
      clearCustomPermissions:
          clearCustomPermissions || (roleChanged && customPermissions == null),
    );

    final updatedRecord = oldRecord.copyWith(
      user: updatedUser,
      updatedAt: DateTime.now(),
    );
    if (cleanUser != oldKey) {
      // Preserve map order while updating username key
      final rebuilt = <String, StoredStaffAccount>{};
      for (final entry in _accounts.entries) {
        if (entry.key == oldKey) {
          rebuilt[cleanUser] = updatedRecord;
        } else {
          rebuilt[entry.key] = entry.value;
        }
      }
      _accounts
        ..clear()
        ..addAll(rebuilt);
    } else {
      _accounts[cleanUser] = updatedRecord;
    }

    if (currentSignedIn?.id == userId) {
      state = AsyncData(updatedUser);
      final activeSession = _security.state.activeSession;
      if (activeSession != null) {
        _security.updateState(
          _security.state.copyWith(
            activeSession: activeSession.copyWith(user: updatedUser),
          ),
        );
      }
    }

    _syncUsersNotifier();
    _recordAudit(
      type: AuthAuditEventType.userUpdated,
      username: cleanUser,
      role: updatedUser.role,
      message:
          'Updated profile for "${updatedUser.displayName}" (${updatedUser.role.label} • ${updatedUser.employeeCode}) by $performedBy.',
    );

    return updatedUser;
  }

  /// Resets a staff member's password and/or 4-digit Quick PIN using salted HMAC-SHA256.
  AppUser resetUserCredentials({
    required String userId,
    String? newPassword,
    String? newPin,
    bool? pinEnabled,
    String performedBy = 'Admin',
  }) {
    final existingEntry = _findRecordById(userId);
    if (existingEntry == null) {
      throw const AuthException('Staff account not found.');
    }

    final hasNewPassword = newPassword != null && newPassword.isNotEmpty;
    final hasNewPin = newPin != null && newPin.isNotEmpty;

    if (!hasNewPassword && !hasNewPin && pinEnabled == null) {
      throw const AuthException(
        'Provide a new password, a new 4-digit PIN, or update Quick PIN access.',
      );
    }

    if (hasNewPassword && newPassword.length < 6) {
      throw const AuthException(
        'New password must be at least 6 characters.',
        field: AuthErrorField.password,
      );
    }

    if (hasNewPin && !RegExp(r'^\d{4}$').hasMatch(newPin)) {
      throw const AuthException(
        'New Quick PIN must be an exact 4-digit number.',
        field: AuthErrorField.pin,
      );
    }

    final key = existingEntry.key;
    final oldRecord = existingEntry.value;
    final updatedUser = pinEnabled != null
        ? oldRecord.user.copyWith(pinEnabled: pinEnabled)
        : oldRecord.user;

    final updatedPasswordHash = hasNewPassword
        ? PasswordHasher.hashSecret(newPassword, salt: oldRecord.salt)
        : oldRecord.passwordHash;
    final updatedPinHash = hasNewPin
        ? PasswordHasher.hashSecret(newPin, salt: '${oldRecord.salt}::pin')
        : oldRecord.pinHash;

    _accounts[key] = oldRecord.copyWith(
      user: updatedUser,
      passwordHash: updatedPasswordHash,
      pinHash: updatedPinHash,
      updatedAt: DateTime.now(),
    );

    if (state.valueOrNull?.id == userId) {
      state = AsyncData(updatedUser);
    }

    final changedParts = <String>[
      if (hasNewPassword) 'Password',
      if (hasNewPin) '4-Digit Quick PIN',
      if (pinEnabled != null)
        (pinEnabled ? 'Quick PIN Enabled' : 'Quick PIN Disabled'),
    ];

    _syncUsersNotifier();
    _recordAudit(
      type: AuthAuditEventType.credentialsReset,
      username: updatedUser.username,
      role: updatedUser.role,
      message:
          'Credentials updated (${changedParts.join(", ")}) for ${updatedUser.displayName} by $performedBy.',
    );

    return updatedUser;
  }

  /// Activates or suspends a staff account with safety guards.
  AppUser toggleUserActiveStatus(
    String userId, {
    String performedBy = 'Admin',
    String? reason,
  }) {
    final existingEntry = _findRecordById(userId);
    if (existingEntry == null) {
      throw const AuthException('Staff account not found.');
    }

    final key = existingEntry.key;
    final oldRecord = existingEntry.value;
    final oldUser = oldRecord.user;
    final nextActive = !oldUser.active;

    if (!nextActive) {
      if (state.valueOrNull?.id == userId) {
        throw const AuthException(
          'You cannot suspend your own currently signed-in account.',
        );
      }
      if (oldUser.role == UserRole.admin &&
          _activeAdminCount(excludingUserId: userId) == 0) {
        throw const AuthException(
          'Cannot suspend the last active Administrator account.',
        );
      }
    }

    final updatedUser = oldUser.copyWith(active: nextActive);
    _accounts[key] = oldRecord.copyWith(
      user: updatedUser,
      updatedAt: DateTime.now(),
    );

    _syncUsersNotifier();
    final statusWord = nextActive ? 'Activated' : 'Suspended';
    final reasonSuffix =
        (reason != null && reason.trim().isNotEmpty) ? ' (${reason.trim()})' : '';
    _recordAudit(
      type: AuthAuditEventType.statusChanged,
      username: updatedUser.username,
      role: updatedUser.role,
      message:
          '$statusWord staff account "${updatedUser.displayName}" (${updatedUser.employeeCode}) by $performedBy$reasonSuffix.',
    );

    return updatedUser;
  }

  /// Updates or resets granular RBAC permission overrides for a staff account.
  AppUser updateUserPermissions(
    String userId, {
    Set<Permission>? customPermissions,
    String performedBy = 'Admin',
  }) {
    final existingEntry = _findRecordById(userId);
    if (existingEntry == null) {
      throw const AuthException('Staff account not found.');
    }

    final key = existingEntry.key;
    final oldRecord = existingEntry.value;
    final oldUser = oldRecord.user;

    if (oldUser.role == UserRole.admin &&
        customPermissions != null &&
        !customPermissions.contains(Permission.manageUsers) &&
        _activeAdminCount(excludingUserId: userId) == 0) {
      throw const AuthException(
        'Cannot remove "Manage Staff & RBAC" permission from the last active Administrator.',
      );
    }

    final updatedUser = oldUser.copyWith(
      customPermissions: customPermissions,
      clearCustomPermissions: customPermissions == null,
    );
    _accounts[key] = oldRecord.copyWith(
      user: updatedUser,
      updatedAt: DateTime.now(),
    );

    if (state.valueOrNull?.id == userId) {
      state = AsyncData(updatedUser);
      final activeSession = _security.state.activeSession;
      if (activeSession != null) {
        _security.updateState(
          _security.state.copyWith(
            activeSession: activeSession.copyWith(user: updatedUser),
          ),
        );
      }
    }

    _syncUsersNotifier();
    final modeDesc = customPermissions == null
        ? 'reset to ${updatedUser.role.label} default permissions'
        : 'customized (${customPermissions.length} active permissions)';
    _recordAudit(
      type: AuthAuditEventType.rolePermissionsUpdated,
      username: updatedUser.username,
      role: updatedUser.role,
      message:
          'RBAC permissions for "${updatedUser.displayName}" $modeDesc by $performedBy.',
    );

    return updatedUser;
  }

  /// Permanently removes a staff account if it is not the active session or last Admin.
  bool deleteUser(
    String userId, {
    String performedBy = 'Admin',
  }) {
    final existingEntry = _findRecordById(userId);
    if (existingEntry == null) return false;

    final user = existingEntry.value.user;
    if (state.valueOrNull?.id == userId) {
      throw const AuthException(
        'You cannot delete your own currently signed-in account.',
      );
    }
    if (user.role == UserRole.admin &&
        user.active &&
        _activeAdminCount(excludingUserId: userId) == 0) {
      throw const AuthException(
        'Cannot delete the last active Administrator account.',
      );
    }

    _accounts.remove(existingEntry.key);
    _syncUsersNotifier();
    _recordAudit(
      type: AuthAuditEventType.statusChanged,
      username: user.username,
      role: user.role,
      message:
          'Removed staff account "${user.displayName}" (${user.role.label} • ${user.employeeCode}) by $performedBy.',
    );
    return true;
  }

  Future<void> signOut() async {
    final currentUser = state.valueOrNull;
    if (currentUser != null) {
      _recordAudit(
        type: AuthAuditEventType.logout,
        username: currentUser.username,
        role: currentUser.role,
        message: 'User signed out from terminal.',
      );
    }
    _security.updateState(
      _security.state.copyWith(clearSession: true),
    );
    state = const AsyncData(null);
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    super.dispose();
  }
}

final _staffUsersInternalProvider =
    StateNotifierProvider<StaffUsersNotifier, List<AppUser>>(
  (_) => StaffUsersNotifier(
    AuthController._seedAccounts.values
        .map((r) => r.user)
        .toList(growable: false),
  ),
);

final _staffAccountsInternalProvider =
    StateNotifierProvider<StaffAccountsNotifier, List<StoredStaffAccount>>(
  (_) => StaffAccountsNotifier(
    AuthController._seedAccounts.values.toList(growable: false),
  ),
);

final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<AppUser?>>(
  (ref) {
    final secNotifier = ref.read(authSecurityProvider.notifier);
    final usersNotifier = ref.read(_staffUsersInternalProvider.notifier);
    final accountsNotifier = ref.read(_staffAccountsInternalProvider.notifier);
    return AuthController(secNotifier, usersNotifier, accountsNotifier);
  },
);

/// Reactive list of all POS staff accounts (synchronized with [AuthController]).
final staffUsersProvider = Provider<List<AppUser>>((ref) {
  return ref.watch(_staffUsersInternalProvider);
});

/// Reactive list of full stored staff records (including salted credential hashes) for persistence & database sync.
final staffAccountsProvider = Provider<List<StoredStaffAccount>>((ref) {
  return ref.watch(_staffAccountsInternalProvider);
});
