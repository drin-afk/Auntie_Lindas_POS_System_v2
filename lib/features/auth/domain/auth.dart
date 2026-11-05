enum Permission {
  accessPosTerminal(
    'Access POS Terminal',
    'Process walk-in & counter orders on the Cashier POS screen',
    'POS Terminal & Checkout',
  ),
  manageCustomOrders(
    'Manage Custom Orders',
    'Create, update status, and collect deposits for custom cake orders',
    'POS Terminal & Checkout',
  ),
  applyDiscounts(
    'Apply Discounts',
    'Apply Senior Citizen / PWD and promotional discounts to orders',
    'POS Terminal & Checkout',
  ),
  voidOrderItems(
    'Void & Refund Receipts',
    'Authorize receipt voids and full/partial customer returns',
    'POS Terminal & Checkout',
  ),
  viewSalesReports(
    'View Sales Reports',
    'Access the Admin Analytics & Sales Reports dashboard',
    'Catalog & Operations',
  ),
  manageProducts(
    'Manage Product Catalog',
    'Add, edit, or remove bakery products, variants, and pricing',
    'Catalog & Operations',
  ),
  manageInventory(
    'Manage Stocks & Batches',
    'Record fresh bakes, FIFO batch pulls, and inventory adjustments',
    'Catalog & Operations',
  ),
  manageTransactions(
    'Manage Transactions',
    'Inspect official receipts, verify e-wallet refs, and audit settlements',
    'Catalog & Operations',
  ),
  manageUsers(
    'Manage Staff & RBAC',
    'Create, edit, suspend staff accounts, reset PINs, and configure roles',
    'Security & Administration',
  ),
  authorizeLockoutOverride(
    'Supervisor Lockout Override',
    'Unlock a locked POS terminal or authorize supervisor PIN prompts',
    'Security & Administration',
  );

  const Permission(this.label, this.description, this.category);
  final String label;
  final String description;
  final String category;
}

enum UserRole {
  admin(
    'Admin',
    {
      Permission.accessPosTerminal,
      Permission.manageCustomOrders,
      Permission.applyDiscounts,
      Permission.voidOrderItems,
      Permission.viewSalesReports,
      Permission.manageProducts,
      Permission.manageInventory,
      Permission.manageTransactions,
      Permission.manageUsers,
      Permission.authorizeLockoutOverride,
    },
  ),
  manager(
    'Manager',
    {
      Permission.accessPosTerminal,
      Permission.manageCustomOrders,
      Permission.applyDiscounts,
      Permission.voidOrderItems,
      Permission.viewSalesReports,
      Permission.manageProducts,
      Permission.manageInventory,
      Permission.manageTransactions,
      Permission.authorizeLockoutOverride,
    },
  ),
  cashier(
    'Cashier',
    {
      Permission.accessPosTerminal,
      Permission.manageCustomOrders,
      Permission.applyDiscounts,
    },
  );

  const UserRole(this.label, this.permissions);
  final String label;
  final Set<Permission> permissions;

  bool hasPermission(Permission p) => permissions.contains(p);

  String get defaultHomeRoute =>
      this == UserRole.cashier ? '/cashier' : '/admin';

  String get codePrefix => switch (this) {
        UserRole.admin => 'ADM',
        UserRole.manager => 'MGR',
        UserRole.cashier => 'CSH',
      };

  String get summaryDescription => switch (this) {
        UserRole.admin =>
          'Full system access including Staff & RBAC Management, Catalog, Stocks, Transactions, and Terminal Security.',
        UserRole.manager =>
          'Store operations supervisor with Sales Reports, Catalog, Stocks, Transactions, Voids/Refunds, and Lockout Override.',
        UserRole.cashier =>
          'Front-of-house POS terminal operator for Walk-In Checkout, Custom Cake Orders, and Senior/PWD Discounts.',
      };
}

enum LoginMode {
  credentials('Username & Password'),
  quickPin('Quick PIN');

  const LoginMode(this.label);
  final String label;
}

/// Maps directly to `users` in the ERD (`user_id`, `name`, `username`, `password`, `role`, `created_at`)
/// plus enterprise POS employee metadata (employee code, shift schedule, contact, PIN status, and RBAC overrides).
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    this.employeeCode = 'EMP-001',
    this.active = true,
    this.contactNo = '',
    this.email = '',
    this.shiftSchedule = 'Morning Shift (6:00 AM – 2:00 PM)',
    this.notes = '',
    this.pinEnabled = true,
    this.createdAt,
    this.lastLoginAt,
    this.lastLoginMode,
    this.customPermissions,
  });

  final String id;
  final String username;
  final String displayName;
  final UserRole role;
  final String employeeCode;
  final bool active;
  final String contactNo;
  final String email;
  final String shiftSchedule;
  final String notes;
  final bool pinEnabled;
  final DateTime? createdAt;
  final DateTime? lastLoginAt;
  final LoginMode? lastLoginMode;
  final Set<Permission>? customPermissions;

  /// Effective permissions for this user (custom override if configured, otherwise role default).
  Set<Permission> get effectivePermissions =>
      customPermissions ?? role.permissions;

  bool get hasCustomPermissions => customPermissions != null;

  bool can(Permission permission) =>
      active && effectivePermissions.contains(permission);

  AppUser copyWith({
    String? id,
    String? username,
    String? displayName,
    UserRole? role,
    String? employeeCode,
    bool? active,
    String? contactNo,
    String? email,
    String? shiftSchedule,
    String? notes,
    bool? pinEnabled,
    DateTime? createdAt,
    DateTime? lastLoginAt,
    LoginMode? lastLoginMode,
    Set<Permission>? customPermissions,
    bool clearCustomPermissions = false,
  }) {
    return AppUser(
      id: id ?? this.id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      employeeCode: employeeCode ?? this.employeeCode,
      active: active ?? this.active,
      contactNo: contactNo ?? this.contactNo,
      email: email ?? this.email,
      shiftSchedule: shiftSchedule ?? this.shiftSchedule,
      notes: notes ?? this.notes,
      pinEnabled: pinEnabled ?? this.pinEnabled,
      createdAt: createdAt ?? this.createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      lastLoginMode: lastLoginMode ?? this.lastLoginMode,
      customPermissions: clearCustomPermissions
          ? null
          : (customPermissions ?? this.customPermissions),
    );
  }
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.user,
    required this.issuedAt,
    required this.expiresAt,
    required this.terminalId,
    required this.loginMode,
  });

  final String token;
  final AppUser user;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final String terminalId;
  final LoginMode loginMode;

  bool isExpired([DateTime? now]) => (now ?? DateTime.now()).isAfter(expiresAt);

  AuthSession copyWith({AppUser? user}) {
    return AuthSession(
      token: token,
      user: user ?? this.user,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      terminalId: terminalId,
      loginMode: loginMode,
    );
  }
}

enum AuthAuditEventType {
  loginSuccess('Sign-In Success'),
  loginFailed('Sign-In Failed'),
  accountLockedOut('Terminal Lockout'),
  logout('Signed Out'),
  sessionExpired('Session Expired'),
  unauthorizedRouteBlocked('Access Blocked'),
  userCreated('Staff Account Created'),
  userUpdated('Staff Profile Updated'),
  credentialsReset('Password / PIN Reset'),
  statusChanged('Account Status Changed'),
  rolePermissionsUpdated('RBAC Permissions Updated');

  const AuthAuditEventType(this.label);
  final String label;

  bool get isSecurityWarning =>
      this == AuthAuditEventType.loginFailed ||
      this == AuthAuditEventType.accountLockedOut ||
      this == AuthAuditEventType.unauthorizedRouteBlocked;

  bool get isStaffAdminAction =>
      this == AuthAuditEventType.userCreated ||
      this == AuthAuditEventType.userUpdated ||
      this == AuthAuditEventType.credentialsReset ||
      this == AuthAuditEventType.statusChanged ||
      this == AuthAuditEventType.rolePermissionsUpdated;
}

class AuthAuditEntry {
  const AuthAuditEntry({
    required this.id,
    required this.timestamp,
    required this.eventType,
    required this.username,
    required this.terminalId,
    required this.message,
    this.role,
  });

  final String id;
  final DateTime timestamp;
  final AuthAuditEventType eventType;
  final String username;
  final String terminalId;
  final String message;
  final UserRole? role;
}

class AuthSecurityStatus {
  const AuthSecurityStatus({
    this.failedAttempts = 0,
    this.maxAttempts = 5,
    this.lockedUntil,
    this.activeSession,
    this.rememberedUsername = '',
    this.terminalId = 'POS-TERM-01',
    this.isOfflineMode = true,
    this.auditLog = const [],
  });

  final int failedAttempts;
  final int maxAttempts;
  final DateTime? lockedUntil;
  final AuthSession? activeSession;
  final String rememberedUsername;
  final String terminalId;
  final bool isOfflineMode;
  final List<AuthAuditEntry> auditLog;

  int get remainingAttempts =>
      (maxAttempts - failedAttempts).clamp(0, maxAttempts);

  bool isLockedOut([DateTime? now]) {
    if (lockedUntil == null) return false;
    return (now ?? DateTime.now()).isBefore(lockedUntil!);
  }

  int remainingLockoutSeconds([DateTime? now]) {
    if (!isLockedOut(now)) return 0;
    final diff = lockedUntil!.difference(now ?? DateTime.now()).inSeconds;
    return diff < 0 ? 0 : diff + 1;
  }

  AuthSecurityStatus copyWith({
    int? failedAttempts,
    int? maxAttempts,
    DateTime? lockedUntil,
    bool clearLockout = false,
    AuthSession? activeSession,
    bool clearSession = false,
    String? rememberedUsername,
    String? terminalId,
    bool? isOfflineMode,
    List<AuthAuditEntry>? auditLog,
  }) {
    return AuthSecurityStatus(
      failedAttempts: failedAttempts ?? this.failedAttempts,
      maxAttempts: maxAttempts ?? this.maxAttempts,
      lockedUntil: clearLockout ? null : (lockedUntil ?? this.lockedUntil),
      activeSession:
          clearSession ? null : (activeSession ?? this.activeSession),
      rememberedUsername: rememberedUsername ?? this.rememberedUsername,
      terminalId: terminalId ?? this.terminalId,
      isOfflineMode: isOfflineMode ?? this.isOfflineMode,
      auditLog: auditLog ?? this.auditLog,
    );
  }
}

enum AuthErrorField {
  username,
  password,
  pin,
  general,
}

class AuthException implements Exception {
  const AuthException(
    this.message, {
    this.remainingAttempts,
    this.lockoutSeconds,
    this.field = AuthErrorField.general,
    this.fieldError,
  });

  final String message;
  final int? remainingAttempts;
  final int? lockoutSeconds;
  final AuthErrorField field;
  final String? fieldError;

  @override
  String toString() => message;
}
