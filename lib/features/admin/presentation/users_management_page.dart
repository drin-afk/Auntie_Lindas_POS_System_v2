import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/backend/pos_sync_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/pos_success_dialog.dart';
import '../../auth/domain/auth.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../custom_orders/presentation/custom_orders_providers.dart';
import 'admin_rail.dart';

enum UsersPanelTab {
  directory('Staff Directory & Profiles'),
  rbacMatrix('Roles & Permission Matrix'),
  securityAudit('Security & Access Audit Log');

  const UsersPanelTab(this.label);
  final String label;
}

final usersTabProvider =
    StateProvider<UsersPanelTab>((_) => UsersPanelTab.directory);
final usersRoleFilterProvider = StateProvider<UserRole?>((_) => null);
final usersStatusFilterProvider = StateProvider<String>((_) => 'All');
final usersSearchProvider = StateProvider<String>((_) => '');
final selectedUserIdProvider = StateProvider<String?>((_) => null);
final usersAuditFilterProvider = StateProvider<String>((_) => 'All');
final rbacTargetUserIdProvider = StateProvider<String?>((_) => null);

const List<String> _shiftPresets = [
  'Morning Shift (6:00 AM – 2:00 PM)',
  'Afternoon Shift (2:00 PM – 10:00 PM)',
  'Mid-Day Peak (10:00 AM – 6:00 PM)',
  'Full Day / Flexible',
  'Full Day / Owner-Executive',
];

String _formatUserDateTime(DateTime? dt) {
  if (dt == null) return 'Never signed in';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $h:$m $ampm';
}

String _formatShortDate(DateTime? dt) {
  if (dt == null) return 'N/A';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
}

Color _roleAccentColor(UserRole role) {
  return switch (role) {
    UserRole.admin => AppColors.maroon,
    UserRole.manager => const Color(0xFF00695C),
    UserRole.cashier => const Color(0xFF1565C0),
  };
}

Color _roleSoftBgColor(UserRole role) {
  return switch (role) {
    UserRole.admin => const Color(0xFFFCE4EC),
    UserRole.manager => const Color(0xFFE0F2F1),
    UserRole.cashier => const Color(0xFFE3F2FD),
  };
}

IconData _roleIcon(UserRole role) {
  return switch (role) {
    UserRole.admin => Icons.admin_panel_settings_rounded,
    UserRole.manager => Icons.manage_accounts_rounded,
    UserRole.cashier => Icons.point_of_sale_rounded,
  };
}

class _StaffPerformanceMetrics {
  const _StaffPerformanceMetrics({
    required this.completedReceipts,
    required this.netSalesCentavos,
    required this.customOrdersCount,
    required this.authorizedAuditsCount,
    required this.recentTransactions,
  });

  final int completedReceipts;
  final int netSalesCentavos;
  final int customOrdersCount;
  final int authorizedAuditsCount;
  final List<PosTransaction> recentTransactions;
}

_StaffPerformanceMetrics _computeStaffMetrics({
  required AppUser user,
  required List<PosTransaction> allTransactions,
  required int customOrdersCount,
}) {
  final userTxns = allTransactions.where((t) {
    final matchId = t.userId == user.id;
    final matchName =
        t.cashierName.toLowerCase() == user.displayName.toLowerCase() ||
            t.cashierName.toLowerCase() == user.username.toLowerCase();
    return matchId || matchName;
  }).toList();

  final activeTxns =
      userTxns.where((t) => t.status != TransactionStatus.voided).toList();
  final netSales =
      activeTxns.fold<int>(0, (sum, t) => sum + t.netAmountCentavos);

  final authorizedCount = allTransactions.where((t) {
    if (t.authorizedBy == null || t.authorizedBy!.isEmpty) return false;
    final authLower = t.authorizedBy!.toLowerCase();
    return authLower.contains(user.displayName.toLowerCase()) ||
        authLower.contains(user.username.toLowerCase()) ||
        authLower.contains(user.employeeCode.toLowerCase());
  }).length;

  return _StaffPerformanceMetrics(
    completedReceipts: activeTxns.length,
    netSalesCentavos: netSales,
    customOrdersCount: customOrdersCount,
    authorizedAuditsCount: authorizedCount,
    recentTransactions: userTxns.take(4).toList(),
  );
}

class UsersManagementPage extends ConsumerStatefulWidget {
  const UsersManagementPage({super.key});

  @override
  ConsumerState<UsersManagementPage> createState() =>
      _UsersManagementPageState();
}

class _UsersManagementPageState extends ConsumerState<UsersManagementPage> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(usersSearchProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _currentOperatorLabel() {
    final current = ref.read(authControllerProvider).valueOrNull;
    if (current == null) return 'System Admin';
    return '${current.displayName} (${current.employeeCode})';
  }

  Future<void> _openUserFormDialog(
    BuildContext context, {
    AppUser? existingUser,
  }) async {
    final result = await showDialog<_UserFormDialogResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UserFormDialog(
        existingUser: existingUser,
        performedBy: _currentOperatorLabel(),
      ),
    );

    if (result != null && context.mounted) {
      ref.read(selectedUserIdProvider.notifier).state = result.user.id;
      await showPosSuccessDialog(
        context: context,
        title: result.isNew
            ? 'Staff Account Created!'
            : 'Staff Profile Updated!',
        badgeText: result.isNew ? 'NEW POS STAFF ADDED' : 'PROFILE CHANGES SAVED',
        productName: '${result.user.displayName} (@${result.user.username})',
        icon: result.isNew
            ? Icons.person_add_alt_1_rounded
            : Icons.manage_accounts_rounded,
        highlightIcon: _roleIcon(result.user.role),
        accentColor: _roleAccentColor(result.user.role),
        badgeBgColor: _roleSoftBgColor(result.user.role),
        badgeTextColor: _roleAccentColor(result.user.role),
        highlight:
            '${result.user.role.label} • ${result.user.employeeCode} • ${result.user.active ? "Active" : "Suspended"}',
        details: [
          'Shift Schedule: ${result.user.shiftSchedule}',
          'Quick PIN Access: ${result.user.pinEnabled ? "Enabled (4-Digit PIN)" : "Disabled (Password Only)"}',
          if (result.user.contactNo.isNotEmpty)
            'Contact: ${result.user.contactNo}',
          'Encrypted with Salted HMAC-SHA256 & logged in Security Audit',
        ],
      );
    }
  }

  Future<void> _openResetCredentialsDialog(
    BuildContext context,
    AppUser targetUser,
  ) async {
    final result = await showDialog<_ResetCredentialsResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ResetCredentialsDialog(
        user: targetUser,
        performedBy: _currentOperatorLabel(),
      ),
    );

    if (result != null && context.mounted) {
      await showPosSuccessDialog(
        context: context,
        title: 'Staff Credentials Updated!',
        badgeText: 'HMAC-SHA256 CREDENTIALS RESET',
        productName: '${result.user.displayName} (@${result.user.username})',
        icon: Icons.key_rounded,
        highlightIcon: Icons.verified_user_rounded,
        accentColor: const Color(0xFF2E7D32),
        highlight: result.summaryLabel,
        details: [
          'Employee Code: ${result.user.employeeCode} (${result.user.role.label})',
          'Quick PIN Login: ${result.user.pinEnabled ? "Enabled on Login Keypad" : "Disabled"}',
          'Updated By: ${_currentOperatorLabel()}',
          'Recorded in Terminal Security Audit Trail',
        ],
      );
    }
  }

  Future<void> _openPermissionsDialog(
    BuildContext context,
    AppUser targetUser,
  ) async {
    final updated = await showDialog<AppUser>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UserPermissionsDialog(
        user: targetUser,
        performedBy: _currentOperatorLabel(),
      ),
    );

    if (updated != null && context.mounted) {
      await showPosSuccessDialog(
        context: context,
        title: 'RBAC Permissions Updated!',
        badgeText: updated.hasCustomPermissions
            ? 'CUSTOM PERMISSION OVERRIDE'
            : 'ROLE DEFAULT PERMISSIONS',
        productName: '${updated.displayName} (${updated.role.label})',
        icon: Icons.fact_check_rounded,
        highlightIcon: Icons.security_rounded,
        accentColor: _roleAccentColor(updated.role),
        badgeBgColor: _roleSoftBgColor(updated.role),
        badgeTextColor: _roleAccentColor(updated.role),
        highlight:
            '${updated.effectivePermissions.length} of ${Permission.values.length} POS capabilities granted',
        details: [
          'Permission Mode: ${updated.hasCustomPermissions ? "Custom Staff Override" : "${updated.role.label} Standard Role"}',
          'Authorized By: ${_currentOperatorLabel()}',
          'Immediate effect on POS routes & supervisor overrides',
        ],
      );
    }
  }

  Future<void> _openToggleStatusDialog(
    BuildContext context,
    AppUser targetUser,
  ) async {
    final updated = await showDialog<AppUser>(
      context: context,
      builder: (_) => _ToggleUserStatusDialog(
        user: targetUser,
        performedBy: _currentOperatorLabel(),
      ),
    );

    if (updated != null && context.mounted) {
      final isNowActive = updated.active;
      await showPosSuccessDialog(
        context: context,
        title: isNowActive
            ? 'Staff Account Activated!'
            : 'Staff Account Suspended!',
        badgeText: isNowActive ? 'POS ACCESS RESTORED' : 'TERMINAL LOGIN BLOCKED',
        productName: '${updated.displayName} (@${updated.username})',
        icon: isNowActive ? Icons.check_circle_rounded : Icons.block_rounded,
        highlightIcon: _roleIcon(updated.role),
        accentColor:
            isNowActive ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
        badgeBgColor:
            isNowActive ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
        badgeTextColor:
            isNowActive ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C),
        highlight:
            '${updated.role.label} • ${updated.employeeCode} is now ${isNowActive ? "ACTIVE" : "SUSPENDED"}',
        details: [
          isNowActive
              ? 'Staff member can now sign in via Password and Quick PIN.'
              : 'All terminal sign-in attempts for this account are now blocked.',
          'Historical receipts & custom order attributions remain intact.',
          'Authorized By: ${_currentOperatorLabel()}',
        ],
      );
    }
  }

  Future<void> _openDeleteUserDialog(
    BuildContext context,
    AppUser targetUser,
  ) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteUserConfirmDialog(
        user: targetUser,
        performedBy: _currentOperatorLabel(),
      ),
    );

    if (deleted == true && context.mounted) {
      if (ref.read(selectedUserIdProvider) == targetUser.id) {
        ref.read(selectedUserIdProvider.notifier).state = null;
      }
      await showPosSuccessDialog(
        context: context,
        title: 'Staff Account Removed!',
        badgeText: 'REMOVED FROM STAFF ROSTER',
        productName: '${targetUser.displayName} (@${targetUser.username})',
        icon: Icons.person_remove_rounded,
        highlightIcon: Icons.badge_outlined,
        accentColor: const Color(0xFFC62828),
        badgeBgColor: const Color(0xFFFFEBEE),
        badgeTextColor: const Color(0xFFB71C1C),
        highlight: '${targetUser.role.label} • ${targetUser.employeeCode}',
        details: [
          'Removed By: ${_currentOperatorLabel()}',
          'Historical transaction receipts preserve cashier attribution.',
        ],
      );
    }
  }

  Future<void> _syncStaffNow(BuildContext context) async {
    final syncNotifier = ref.read(posSyncProvider.notifier);
    final syncState = ref.read(posSyncProvider);
    final staffAccounts = ref.read(staffAccountsProvider);

    await syncNotifier.persistCurrentSnapshot(pushToCloud: true);
    bool cloudSynced = false;
    if (syncState.isCloudConfigured) {
      for (final account in staffAccounts) {
        await syncNotifier.enqueueStaffAccount(account);
      }
      cloudSynced = await syncNotifier.syncNow();
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1B5E20),
        content: Text(
          cloudSynced
              ? 'Synced ${staffAccounts.length} staff accounts & permissions to app storage and cloud database.'
              : 'Saved ${staffAccounts.length} staff accounts & permissions to local POS database.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allUsers = ref.watch(staffUsersProvider);
    final syncState = ref.watch(posSyncProvider);
    final currentSignedInUser = ref.watch(authControllerProvider).valueOrNull;
    final securityStatus = ref.watch(authSecurityProvider);
    final allTransactions = ref.watch(transactionsProvider);
    final allCustomOrders = ref.watch(customOrdersProvider);

    final activeTab = ref.watch(usersTabProvider);
    final selectedRole = ref.watch(usersRoleFilterProvider);
    final selectedStatus = ref.watch(usersStatusFilterProvider);
    final query = ref.watch(usersSearchProvider).trim().toLowerCase();

    // Compute store-wide Staff & Security KPIs
    final activeUsers = allUsers.where((u) => u.active).toList();
    final inactiveUsers = allUsers.where((u) => !u.active).toList();
    final adminCount = allUsers.where((u) => u.role == UserRole.admin).length;
    final managerCount =
        allUsers.where((u) => u.role == UserRole.manager).length;
    final cashierCount =
        allUsers.where((u) => u.role == UserRole.cashier).length;
    final pinEnabledCount =
        allUsers.where((u) => u.active && u.pinEnabled).length;
    final supervisorCount = allUsers
        .where((u) => u.can(Permission.authorizeLockoutOverride))
        .length;

    final completedTxns =
        allTransactions.where((t) => t.status != TransactionStatus.voided);
    final totalNetSalesCentavos =
        completedTxns.fold<int>(0, (s, t) => s + t.netAmountCentavos);

    // Filter staff list
    final filteredUsers = allUsers.where((u) {
      if (selectedRole != null && u.role != selectedRole) return false;
      if (selectedStatus == 'Active' && !u.active) return false;
      if (selectedStatus == 'Suspended' && u.active) return false;
      if (selectedStatus == 'PIN Enabled' && !(u.active && u.pinEnabled)) {
        return false;
      }

      if (query.isNotEmpty) {
        final matchName = u.displayName.toLowerCase().contains(query);
        final matchUser = u.username.toLowerCase().contains(query);
        final matchCode = u.employeeCode.toLowerCase().contains(query);
        final matchRole = u.role.label.toLowerCase().contains(query);
        final matchShift = u.shiftSchedule.toLowerCase().contains(query);
        final matchContact = u.contactNo.toLowerCase().contains(query);
        if (!matchName &&
            !matchUser &&
            !matchCode &&
            !matchRole &&
            !matchShift &&
            !matchContact) {
          return false;
        }
      }
      return true;
    }).toList();

    final selectedUserId = ref.watch(selectedUserIdProvider);
    final inspectedUser = filteredUsers.isEmpty
        ? (allUsers.isNotEmpty ? allUsers.first : null)
        : filteredUsers.firstWhere(
            (u) => u.id == selectedUserId,
            orElse: () => filteredUsers.first,
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 760;
        final isCompact = constraints.maxWidth < 980;

        final kpi1 = _UserKpiCard(
          title: 'ACTIVE STAFF ROSTER',
          value: '${activeUsers.length} / ${allUsers.length} Active',
          subtitle:
              '$pinEnabledCount Quick PIN enabled • ${inactiveUsers.length} suspended',
          icon: Icons.badge_rounded,
          accentColor: const Color(0xFF2E7D32),
        );
        final kpi2 = _UserKpiCard(
          title: 'ROLES & RBAC ACCESS',
          value: '$adminCount Admin • $managerCount Mgr • $cashierCount Csh',
          subtitle: '$supervisorCount supervisors with lockout override',
          icon: Icons.admin_panel_settings_rounded,
          accentColor: AppColors.maroon,
        );
        final kpi3 = _UserKpiCard(
          title: 'POS SHIFT ATTRIBUTION',
          value: formatPeso(totalNetSalesCentavos),
          subtitle:
              '${completedTxns.length} receipts • ${allCustomOrders.length} custom orders',
          icon: Icons.point_of_sale_rounded,
          accentColor: const Color(0xFF1565C0),
        );
        final kpi4 = _UserKpiCard(
          title: 'TERMINAL SECURITY & AUDIT',
          value: securityStatus.isLockedOut()
              ? 'LOCKED (${securityStatus.remainingLockoutSeconds()}s)'
              : securityStatus.terminalId,
          subtitle:
              '${securityStatus.auditLog.length} audit logs • HMAC-SHA256 (${securityStatus.remainingAttempts}/${securityStatus.maxAttempts} tries)',
          icon: securityStatus.isLockedOut()
              ? Icons.lock_clock_rounded
              : Icons.verified_user_rounded,
          accentColor: securityStatus.isLockedOut()
              ? const Color(0xFFC62828)
              : const Color(0xFF00695C),
        );

        return Scaffold(
          bottomNavigationBar:
              isPhone ? const AdminBottomNavBar(current: 'users') : null,
          body: AppBackground(
            child: Row(
              children: [
                if (!isPhone) const AdminRail(current: 'users'),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isPhone ? 12 : 32,
                      isPhone ? 10 : 18,
                      isPhone ? 12 : 32,
                      isPhone ? 10 : 20,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: isPhone ? 22 : 30,
                              backgroundColor: Colors.white,
                              backgroundImage:
                                  const AssetImage('assets/images/logo.png'),
                            ),
                            SizedBox(width: isPhone ? 10 : 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Users & Staff Management',
                                      style: GoogleFonts.leagueSpartan(
                                        fontSize: isPhone ? 26 : 38,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        height: 1.05,
                                        shadows: const [
                                          Shadow(
                                            blurRadius: 6,
                                            color: Colors.black38,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        Text(
                                          '${allUsers.length} staff accounts',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: isPhone ? 12 : 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          '•',
                                          style:
                                              TextStyle(color: Colors.white70),
                                        ),
                                        const SizedBox(width: 8),
                                        _HeaderStatusPill(
                                          label: '${activeUsers.length} Active',
                                          color: const Color(0xFF2E7D32),
                                          selected: selectedStatus == 'Active',
                                          onTap: () {
                                            ref
                                                .read(usersTabProvider.notifier)
                                                .state =
                                                UsersPanelTab.directory;
                                            ref
                                                .read(usersStatusFilterProvider
                                                    .notifier)
                                                .state =
                                                selectedStatus == 'Active'
                                                    ? 'All'
                                                    : 'Active';
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _HeaderStatusPill(
                                          label: '$adminCount Admins',
                                          color: AppColors.maroon,
                                          selected:
                                              selectedRole == UserRole.admin,
                                          onTap: () {
                                            ref
                                                .read(usersTabProvider.notifier)
                                                .state =
                                                UsersPanelTab.directory;
                                            ref
                                                .read(usersRoleFilterProvider
                                                    .notifier)
                                                .state =
                                                selectedRole == UserRole.admin
                                                    ? null
                                                    : UserRole.admin;
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _HeaderStatusPill(
                                          label: '$managerCount Managers',
                                          color: const Color(0xFF00695C),
                                          selected:
                                              selectedRole == UserRole.manager,
                                          onTap: () {
                                            ref
                                                .read(usersTabProvider.notifier)
                                                .state =
                                                UsersPanelTab.directory;
                                            ref
                                                .read(usersRoleFilterProvider
                                                    .notifier)
                                                .state =
                                                selectedRole == UserRole.manager
                                                    ? null
                                                    : UserRole.manager;
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        _HeaderStatusPill(
                                          label: '$cashierCount Cashiers',
                                          color: const Color(0xFF1565C0),
                                          selected:
                                              selectedRole == UserRole.cashier,
                                          onTap: () {
                                            ref
                                                .read(usersTabProvider.notifier)
                                                .state =
                                                UsersPanelTab.directory;
                                            ref
                                                .read(usersRoleFilterProvider
                                                    .notifier)
                                                .state =
                                                selectedRole == UserRole.cashier
                                                    ? null
                                                    : UserRole.cashier;
                                          },
                                        ),
                                        if (inactiveUsers.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          _HeaderStatusPill(
                                            label:
                                                '${inactiveUsers.length} Suspended',
                                            color: const Color(0xFFC62828),
                                            selected:
                                                selectedStatus == 'Suspended',
                                            onTap: () {
                                              ref
                                                  .read(
                                                      usersTabProvider.notifier)
                                                  .state =
                                                  UsersPanelTab.directory;
                                              ref
                                                  .read(
                                                      usersStatusFilterProvider
                                                          .notifier)
                                                  .state =
                                                  selectedStatus == 'Suspended'
                                                      ? 'All'
                                                      : 'Suspended';
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: Size(0, isPhone ? 40 : 48),
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.92),
                                foregroundColor: const Color(0xFF1B5E20),
                                side: const BorderSide(
                                  color: Color(0xFFA5D6A7),
                                  width: 1.4,
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: isPhone ? 10 : 16,
                                  vertical: isPhone ? 8 : 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              onPressed: syncState.isSyncing
                                  ? null
                                  : () => _syncStaffNow(context),
                              icon: Icon(
                                syncState.isSyncing
                                    ? Icons.sync_rounded
                                    : Icons.cloud_done_rounded,
                                size: isPhone ? 16 : 18,
                              ),
                              label: Text(
                                syncState.isSyncing
                                    ? 'Syncing...'
                                    : (isPhone ? 'Sync' : 'Sync Staff'),
                                style: TextStyle(
                                  fontSize: isPhone ? 12 : 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: Size(0, isPhone ? 40 : 48),
                                backgroundColor: AppColors.maroon,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  horizontal: isPhone ? 14 : 22,
                                  vertical: isPhone ? 8 : 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                elevation: 4,
                              ),
                              onPressed: () => _openUserFormDialog(context),
                              icon: Icon(
                                Icons.person_add_alt_1_rounded,
                                size: isPhone ? 18 : 20,
                              ),
                              label: Text(
                                isPhone ? 'Add Staff' : '+ Add Staff Member',
                                style: TextStyle(
                                  fontSize: isPhone ? 13 : 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: isPhone ? 8 : 12),

                        // 4 Real-Time KPI Summary Cards
                        if (isCompact) ...[
                          Row(
                            children: [
                              Expanded(child: kpi1),
                              const SizedBox(width: 8),
                              Expanded(child: kpi2),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: kpi3),
                              const SizedBox(width: 8),
                              Expanded(child: kpi4),
                            ],
                          ),
                        ] else
                          Row(
                            children: [
                              Expanded(child: kpi1),
                              const SizedBox(width: 12),
                              Expanded(child: kpi2),
                              const SizedBox(width: 12),
                              Expanded(child: kpi3),
                              const SizedBox(width: 12),
                              Expanded(child: kpi4),
                            ],
                          ),
                        SizedBox(height: isPhone ? 8 : 12),

                        // 3-View Workspace Switcher + Filter Toolbar
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isPhone ? 10 : 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFFFFBF7).withValues(alpha: .95),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(0xFFE5D5C5),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  // Workspace Mode Tabs
                                  Expanded(
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          for (final tab
                                              in UsersPanelTab.values) ...[
                                            _WorkspaceTabButton(
                                              label: tab.label,
                                              icon: switch (tab) {
                                                UsersPanelTab.directory =>
                                                  Icons.people_alt_rounded,
                                                UsersPanelTab.rbacMatrix =>
                                                  Icons.security_rounded,
                                                UsersPanelTab.securityAudit =>
                                                  Icons.history_edu_rounded,
                                              },
                                              selected: activeTab == tab,
                                              badgeCount: switch (tab) {
                                                UsersPanelTab.directory =>
                                                  allUsers.length,
                                                UsersPanelTab.rbacMatrix =>
                                                  Permission.values.length,
                                                UsersPanelTab.securityAudit =>
                                                  securityStatus
                                                      .auditLog.length,
                                              },
                                              onTap: () => ref
                                                  .read(
                                                      usersTabProvider.notifier)
                                                  .state = tab,
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (!isPhone &&
                                      activeTab ==
                                          UsersPanelTab.directory) ...[
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 220,
                                      height: 36,
                                      child: TextField(
                                        controller: _searchController,
                                        onChanged: (val) => ref
                                            .read(usersSearchProvider.notifier)
                                            .state = val,
                                        style: const TextStyle(fontSize: 13),
                                        decoration: InputDecoration(
                                          hintText:
                                              'Search name, @user, code, shift...',
                                          hintStyle: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.black45,
                                          ),
                                          prefixIcon: const Icon(
                                            Icons.search_rounded,
                                            size: 18,
                                            color: AppColors.maroon,
                                          ),
                                          suffixIcon: query.isNotEmpty
                                              ? IconButton(
                                                  icon: const Icon(
                                                    Icons.clear_rounded,
                                                    size: 16,
                                                  ),
                                                  onPressed: () {
                                                    _searchController.clear();
                                                    ref
                                                        .read(
                                                            usersSearchProvider
                                                                .notifier)
                                                        .state = '';
                                                  },
                                                )
                                              : null,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 0,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (isPhone &&
                                  activeTab == UsersPanelTab.directory) ...[
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 36,
                                  child: TextField(
                                    controller: _searchController,
                                    onChanged: (val) => ref
                                        .read(usersSearchProvider.notifier)
                                        .state = val,
                                    style: const TextStyle(fontSize: 13),
                                    decoration: InputDecoration(
                                      hintText:
                                          'Search name, @user, code, shift...',
                                      hintStyle: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.black45,
                                      ),
                                      prefixIcon: const Icon(
                                        Icons.search_rounded,
                                        size: 18,
                                        color: AppColors.maroon,
                                      ),
                                      suffixIcon: query.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(
                                                Icons.clear_rounded,
                                                size: 16,
                                              ),
                                              onPressed: () {
                                                _searchController.clear();
                                                ref
                                                    .read(usersSearchProvider
                                                        .notifier)
                                                    .state = '';
                                              },
                                            )
                                          : null,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 0,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: isPhone ? 8 : 12),

                        // Main Workspace Body
                        Expanded(
                          child: switch (activeTab) {
                            UsersPanelTab.directory => _buildDirectoryWorkspace(
                                context: context,
                                filteredUsers: filteredUsers,
                                inspectedUser: inspectedUser,
                                currentSignedInUser: currentSignedInUser,
                                allTransactions: allTransactions,
                                selectedStatus: selectedStatus,
                                isCompact: isCompact,
                              ),
                            UsersPanelTab.rbacMatrix =>
                              _buildRbacMatrixWorkspace(
                                context: context,
                                allUsers: allUsers,
                                isCompact: isCompact,
                              ),
                            UsersPanelTab.securityAudit =>
                              _buildSecurityAuditWorkspace(
                                context: context,
                                securityStatus: securityStatus,
                                allUsers: allUsers,
                                isCompact: isCompact,
                              ),
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showMobileUserInspectorSheet(
    BuildContext context, {
    required AppUser user,
    required bool isCurrentUser,
    required _StaffPerformanceMetrics metrics,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => FractionallySizedBox(
        heightFactor: 0.88,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: _UserInspectorCard(
            user: user,
            isCurrentUser: isCurrentUser,
            metrics: metrics,
            onEdit: () {
              Navigator.of(sheetCtx).pop();
              _openUserFormDialog(context, existingUser: user);
            },
            onResetCredentials: () {
              Navigator.of(sheetCtx).pop();
              _openResetCredentialsDialog(context, user);
            },
            onCustomizePermissions: () {
              Navigator.of(sheetCtx).pop();
              _openPermissionsDialog(context, user);
            },
            onToggleStatus: () {
              Navigator.of(sheetCtx).pop();
              _openToggleStatusDialog(context, user);
            },
            onDelete: () {
              Navigator.of(sheetCtx).pop();
              _openDeleteUserDialog(context, user);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDirectoryWorkspace({
    required BuildContext context,
    required List<AppUser> filteredUsers,
    required AppUser? inspectedUser,
    required AppUser? currentSignedInUser,
    required List<PosTransaction> allTransactions,
    required String selectedStatus,
    required bool isCompact,
  }) {
    final allOrders = ref.watch(customOrdersProvider);

    final rosterContainer = Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF7).withValues(alpha: .96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5D5C5)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Status Sub-filter Bar
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF6EFEA),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(21),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    size: 18,
                    color: AppColors.maroon,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'STAFF ROSTER (${filteredUsers.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.maroon,
                    ),
                  ),
                  const SizedBox(width: 14),
                  for (final status in [
                    'All',
                    'Active',
                    'Suspended',
                    'PIN Enabled',
                  ]) ...[
                    _CompactFilterPill(
                      label: status,
                      selected: selectedStatus == status,
                      onTap: () => ref
                          .read(usersStatusFilterProvider.notifier)
                          .state = status,
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          // Table Column Headers + Rows (horizontally scrollable on compact screens)
          Expanded(
            child: LayoutBuilder(
              builder: (context, tableConstraints) {
                final tableContent = Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFE5D5C5)),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: Text(
                              'STAFF MEMBER & CODE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'ROLE & SHIFT SCHEDULE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'AUTH & LAST LOGIN',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'POS ACTIVITY',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 156,
                            child: Text(
                              'STATUS & ACTIONS',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filteredUsers.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.person_search_rounded,
                                    size: 48,
                                    color:
                                        AppColors.brown.withValues(alpha: .45),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'No staff accounts match the active filters.',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.brown,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: () {
                                      _searchController.clear();
                                      ref
                                          .read(usersSearchProvider.notifier)
                                          .state = '';
                                      ref
                                          .read(
                                              usersRoleFilterProvider.notifier)
                                          .state = null;
                                      ref
                                          .read(usersStatusFilterProvider
                                              .notifier)
                                          .state = 'All';
                                    },
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Reset All Filters'),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              itemCount: filteredUsers.length,
                              separatorBuilder: (_, __) => const Divider(
                                height: 1,
                                color: Color(0xFFF0E6DC),
                              ),
                              itemBuilder: (context, index) {
                                final user = filteredUsers[index];
                                final isSelected =
                                    inspectedUser?.id == user.id;
                                final isCurrentUser =
                                    currentSignedInUser?.id == user.id;
                                final customOrdersCount = allOrders
                                    .where((o) =>
                                        o.userId == user.id ||
                                        o.cashierName.toLowerCase() ==
                                            user.displayName.toLowerCase() ||
                                        o.cashierCode.toUpperCase() ==
                                            user.employeeCode.toUpperCase())
                                    .length;
                                final metrics = _computeStaffMetrics(
                                  user: user,
                                  allTransactions: allTransactions,
                                  customOrdersCount: customOrdersCount,
                                );

                                return InkWell(
                                  onTap: () {
                                    ref
                                        .read(selectedUserIdProvider.notifier)
                                        .state = user.id;
                                    if (isCompact) {
                                      _showMobileUserInspectorSheet(
                                        context,
                                        user: user,
                                        isCurrentUser: isCurrentUser,
                                        metrics: metrics,
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? const Color(0xFFFFF3E0)
                                              .withValues(alpha: .85)
                                          : Colors.transparent,
                                      border: Border(
                                        left: BorderSide(
                                          color: isSelected
                                              ? AppColors.maroon
                                              : Colors.transparent,
                                          width: 4,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        // 1. Staff Member & Code
                                        Expanded(
                                          flex: 4,
                                          child: Row(
                                            children: [
                                              CircleAvatar(
                                                radius: 20,
                                                backgroundColor: user.active
                                                    ? _roleAccentColor(
                                                        user.role)
                                                    : Colors.grey.shade500,
                                                child: Text(
                                                  user.displayName.isNotEmpty
                                                      ? user.displayName[0]
                                                          .toUpperCase()
                                                      : 'U',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Flexible(
                                                          child: Text(
                                                            user.displayName,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 14.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: user.active
                                                                  ? AppColors
                                                                      .maroon
                                                                  : Colors
                                                                      .black54,
                                                              decoration: user
                                                                      .active
                                                                  ? null
                                                                  : TextDecoration
                                                                      .lineThrough,
                                                            ),
                                                          ),
                                                        ),
                                                        if (isCurrentUser) ...[
                                                          const SizedBox(
                                                              width: 6),
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 6,
                                                              vertical: 1.5,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: AppColors
                                                                  .maroon,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          6),
                                                            ),
                                                            child: const Text(
                                                              'YOU',
                                                              style: TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 9.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Row(
                                                      children: [
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 6,
                                                            vertical: 1,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: const Color(
                                                                0xFFF2E8DF),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        6),
                                                          ),
                                                          child: Text(
                                                            user.employeeCode,
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 10.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: AppColors
                                                                  .brown,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 6),
                                                        Flexible(
                                                          child: Text(
                                                            '@${user.username}',
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 12,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: Colors
                                                                  .black54,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),

                                        // 2. Role & Shift Schedule
                                        Expanded(
                                          flex: 3,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 8,
                                                      vertical: 3,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: _roleSoftBgColor(
                                                          user.role),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                      border: Border.all(
                                                        color: _roleAccentColor(
                                                                user.role)
                                                            .withValues(
                                                                alpha: .3),
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          _roleIcon(user.role),
                                                          size: 12,
                                                          color:
                                                              _roleAccentColor(
                                                                  user.role),
                                                        ),
                                                        const SizedBox(
                                                            width: 4),
                                                        Text(
                                                          user.role.label
                                                              .toUpperCase(),
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            color:
                                                                _roleAccentColor(
                                                                    user.role),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  if (user
                                                      .hasCustomPermissions) ...[
                                                    const SizedBox(width: 5),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 5,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                            0xFFFFF3E0),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                        border: Border.all(
                                                          color: const Color(
                                                              0xFFE65100),
                                                        ),
                                                      ),
                                                      child: const Text(
                                                        'CUSTOM RBAC',
                                                        style: TextStyle(
                                                          fontSize: 9,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color:
                                                              Color(0xFFE65100),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                user.shiftSchedule,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.black87,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),

                                        // 3. Auth & Quick PIN
                                        Expanded(
                                          flex: 3,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Icon(
                                                    user.pinEnabled
                                                        ? Icons.dialpad_rounded
                                                        : Icons
                                                            .password_rounded,
                                                    size: 13,
                                                    color: user.pinEnabled
                                                        ? const Color(
                                                            0xFF2E7D32)
                                                        : Colors.black54,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      user.pinEnabled
                                                          ? 'Password + PIN'
                                                          : 'Password Only',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: user.pinEnabled
                                                            ? const Color(
                                                                0xFF1B5E20)
                                                            : Colors.black54,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                _formatUserDateTime(
                                                    user.lastLoginAt),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),

                                        // 4. POS Activity
                                        Expanded(
                                          flex: 2,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                formatPeso(
                                                    metrics.netSalesCentavos),
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w900,
                                                  color: AppColors.maroon,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${metrics.completedReceipts} receipts • ${metrics.customOrdersCount} orders',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),

                                        // 5. Status & Actions
                                        SizedBox(
                                          width: 156,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              Flexible(
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: user.active
                                                        ? const Color(
                                                            0xFFE8F5E9)
                                                        : const Color(
                                                            0xFFFFEBEE),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                  child: Text(
                                                    user.active
                                                        ? 'ACTIVE'
                                                        : 'SUSPENDED',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: user.active
                                                          ? const Color(
                                                              0xFF1B5E20)
                                                          : const Color(
                                                              0xFFB71C1C),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 2),
                                              IconButton(
                                                tooltip: 'Edit Profile',
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 32,
                                                  minHeight: 32,
                                                ),
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 17,
                                                  color: AppColors.maroon,
                                                ),
                                                onPressed: () =>
                                                    _openUserFormDialog(
                                                  context,
                                                  existingUser: user,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Reset Password / PIN',
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 32,
                                                  minHeight: 32,
                                                ),
                                                icon: const Icon(
                                                  Icons.key_rounded,
                                                  size: 17,
                                                  color: AppColors.brown,
                                                ),
                                                onPressed: () =>
                                                    _openResetCredentialsDialog(
                                                  context,
                                                  user,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );

                if (tableConstraints.maxWidth < 740) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 780,
                      height: tableConstraints.maxHeight,
                      child: tableContent,
                    ),
                  );
                }
                return tableContent;
              },
            ),
          ),
        ],
      ),
    );

    if (isCompact) {
      return rosterContainer;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 7,
          child: rosterContainer,
        ),
        const SizedBox(width: 14),

        // Right: Live Staff Profile & Performance Inspector Card
        Expanded(
          flex: 4,
          child: inspectedUser == null
              ? const SizedBox.shrink()
              : _UserInspectorCard(
                  user: inspectedUser,
                  isCurrentUser: currentSignedInUser?.id == inspectedUser.id,
                  metrics: _computeStaffMetrics(
                    user: inspectedUser,
                    allTransactions: allTransactions,
                    customOrdersCount: allOrders
                        .where((o) =>
                            o.userId == inspectedUser.id ||
                            o.cashierName.toLowerCase() ==
                                inspectedUser.displayName.toLowerCase() ||
                            o.cashierCode.toUpperCase() ==
                                inspectedUser.employeeCode.toUpperCase())
                        .length,
                  ),
                  onEdit: () => _openUserFormDialog(
                    context,
                    existingUser: inspectedUser,
                  ),
                  onResetCredentials: () => _openResetCredentialsDialog(
                    context,
                    inspectedUser,
                  ),
                  onCustomizePermissions: () => _openPermissionsDialog(
                    context,
                    inspectedUser,
                  ),
                  onToggleStatus: () => _openToggleStatusDialog(
                    context,
                    inspectedUser,
                  ),
                  onDelete: () => _openDeleteUserDialog(
                    context,
                    inspectedUser,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildRbacMatrixWorkspace({
    required BuildContext context,
    required List<AppUser> allUsers,
    required bool isCompact,
  }) {
    final targetUserId = ref.watch(rbacTargetUserIdProvider);
    final selectedTargetUser = allUsers
        .where((u) => u.id == targetUserId)
        .firstOrNull;

    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF7).withValues(alpha: .96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5D5C5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Role Cards Row
          if (isCompact)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final role in UserRole.values) ...[
                    SizedBox(
                      width: 260,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _roleSoftBgColor(role).withValues(alpha: .55),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color:
                                _roleAccentColor(role).withValues(alpha: .35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _roleIcon(role),
                                  color: _roleAccentColor(role),
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${role.label.toUpperCase()} (${role.codePrefix})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: _roleAccentColor(role),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              role.summaryDescription,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.black87,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (role != UserRole.values.last) const SizedBox(width: 10),
                  ],
                ],
              ),
            )
          else
            Row(
              children: [
                for (final role in UserRole.values) ...[
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _roleSoftBgColor(role).withValues(alpha: .55),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _roleAccentColor(role).withValues(alpha: .35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _roleIcon(role),
                                color: _roleAccentColor(role),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${role.label.toUpperCase()} (${role.codePrefix})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: _roleAccentColor(role),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${allUsers.where((u) => u.role == role).length} staff • ${role.permissions.length} perms',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _roleAccentColor(role),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            role.summaryDescription,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.black87,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (role != UserRole.values.last) const SizedBox(width: 12),
                ],
              ],
            ),
          const SizedBox(height: 12),

          // Staff Custom RBAC Selector Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF6EFEA),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: AppColors.maroon,
                ),
                const SizedBox(width: 8),
                if (!isCompact) ...[
                  const Text(
                    'Inspect / Customize Staff RBAC:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.maroon,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _CompactFilterPill(
                          label: 'Standard Role Matrix Only',
                          selected: selectedTargetUser == null,
                          onTap: () => ref
                              .read(rbacTargetUserIdProvider.notifier)
                              .state = null,
                        ),
                        const SizedBox(width: 6),
                        for (final u in allUsers) ...[
                          _CompactFilterPill(
                            label:
                                '${u.displayName} (${u.role.label}${u.hasCustomPermissions ? " • Custom" : ""})',
                            selected: selectedTargetUser?.id == u.id,
                            color: _roleAccentColor(u.role),
                            onTap: () => ref
                                .read(rbacTargetUserIdProvider.notifier)
                                .state = u.id,
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ),
                if (selectedTargetUser != null) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.maroon,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () =>
                        _openPermissionsDialog(context, selectedTargetUser),
                    icon: const Icon(Icons.admin_panel_settings_outlined,
                        size: 15),
                    label: Text(
                      isCompact
                          ? 'Edit RBAC'
                          : 'Edit ${selectedTargetUser.displayName} RBAC',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Permission Matrix Table Header + Rows
          Expanded(
            child: LayoutBuilder(
              builder: (context, matrixConstraints) {
                final matrixContent = Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFAF3EC),
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(12)),
                        border:
                            Border(bottom: BorderSide(color: Color(0xFFE5D5C5))),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            flex: 5,
                            child: Text(
                              'POS CAPABILITY & SECURITY PERMISSION',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          const Expanded(
                            flex: 2,
                            child: Center(
                              child: Text(
                                'ADMIN DEFAULT',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.maroon,
                                ),
                              ),
                            ),
                          ),
                          const Expanded(
                            flex: 2,
                            child: Center(
                              child: Text(
                                'MANAGER DEFAULT',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF00695C),
                                ),
                              ),
                            ),
                          ),
                          const Expanded(
                            flex: 2,
                            child: Center(
                              child: Text(
                                'CASHIER DEFAULT',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1565C0),
                                ),
                              ),
                            ),
                          ),
                          if (selectedTargetUser != null)
                            Expanded(
                              flex: 3,
                              child: Center(
                                child: Text(
                                  '${selectedTargetUser.displayName.toUpperCase()} (LIVE TOGGLE)',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFE65100),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        itemCount: Permission.values.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, color: Color(0xFFF0E6DC)),
                        itemBuilder: (context, index) {
                          final perm = Permission.values[index];
                          final adminHas = UserRole.admin.hasPermission(perm);
                          final managerHas =
                              UserRole.manager.hasPermission(perm);
                          final cashierHas =
                              UserRole.cashier.hasPermission(perm);
                          final targetHas = selectedTargetUser
                                  ?.effectivePermissions
                                  .contains(perm) ??
                              false;

                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              perm.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.maroon,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF2E8DF),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              perm.category,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.brown,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        perm.description,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Center(
                                    child: _MatrixPermissionBadge(
                                        granted: adminHas),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Center(
                                    child: _MatrixPermissionBadge(
                                        granted: managerHas),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Center(
                                    child: _MatrixPermissionBadge(
                                        granted: cashierHas),
                                  ),
                                ),
                                if (selectedTargetUser != null)
                                  Expanded(
                                    flex: 3,
                                    child: Center(
                                      child: Switch.adaptive(
                                        value: targetHas,
                                        activeThumbColor: AppColors.maroon,
                                        onChanged: (nextVal) {
                                          final nextSet = Set<Permission>.from(
                                            selectedTargetUser
                                                .effectivePermissions,
                                          );
                                          if (nextVal) {
                                            nextSet.add(perm);
                                          } else {
                                            nextSet.remove(perm);
                                          }
                                          try {
                                            ref
                                                .read(authControllerProvider
                                                    .notifier)
                                                .updateUserPermissions(
                                                  selectedTargetUser.id,
                                                  customPermissions: nextSet,
                                                  performedBy:
                                                      _currentOperatorLabel(),
                                                );
                                          } on AuthException catch (e) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(content: Text(e.message)),
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );

                if (matrixConstraints.maxWidth < 700) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 740,
                      height: matrixConstraints.maxHeight,
                      child: matrixContent,
                    ),
                  );
                }
                return matrixContent;
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityAuditWorkspace({
    required BuildContext context,
    required AuthSecurityStatus securityStatus,
    required List<AppUser> allUsers,
    required bool isCompact,
  }) {
    final auditFilter = ref.watch(usersAuditFilterProvider);
    final filteredLogs = securityStatus.auditLog.where((entry) {
      if (auditFilter == 'Sign-Ins & Logouts') {
        return entry.eventType == AuthAuditEventType.loginSuccess ||
            entry.eventType == AuthAuditEventType.logout;
      }
      if (auditFilter == 'Failed & Lockouts') {
        return entry.eventType.isSecurityWarning;
      }
      if (auditFilter == 'Staff & RBAC Changes') {
        return entry.eventType.isStaffAdminAction;
      }
      return true;
    }).toList();

    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF7).withValues(alpha: .96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5D5C5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Security Policy & Lockout Control Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: securityStatus.isLockedOut()
                  ? const Color(0xFFFFEBEE)
                  : const Color(0xFFF6EFEA),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: securityStatus.isLockedOut()
                    ? const Color(0xFFC62828)
                    : const Color(0xFFE5D5C5),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  securityStatus.isLockedOut()
                      ? Icons.gpp_bad_rounded
                      : Icons.shield_rounded,
                  color: securityStatus.isLockedOut()
                      ? const Color(0xFFC62828)
                      : AppColors.maroon,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        securityStatus.isLockedOut()
                            ? 'TERMINAL LOCKED OUT — ${securityStatus.remainingLockoutSeconds()}s REMAINING'
                            : 'POS TERMINAL SECURITY POLICY & CRYPTOGRAPHIC PROTECTION',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: securityStatus.isLockedOut()
                              ? const Color(0xFFB71C1C)
                              : AppColors.maroon,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Terminal: ${securityStatus.terminalId} • Hashing: Salted HMAC-SHA256 (1,000x Constant-Time) • Lockout Policy: ${securityStatus.maxAttempts} failed tries → 30s lock • Active Failed Attempts: ${securityStatus.failedAttempts}/${securityStatus.maxAttempts}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
                if (securityStatus.failedAttempts > 0 ||
                    securityStatus.isLockedOut())
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: () {
                      ref
                          .read(authControllerProvider.notifier)
                          .clearLockoutAndResetFailures(
                            performedBy: _currentOperatorLabel(),
                          );
                      showPosSuccessDialog(
                        context: context,
                        title: 'Terminal Security Reset!',
                        badgeText: 'LOCKOUT & FAILED COUNTER CLEARED',
                        productName: securityStatus.terminalId,
                        icon: Icons.lock_open_rounded,
                        highlight:
                            'Failed login counter reset to 0 / ${securityStatus.maxAttempts}',
                        details: [
                          'Authorized By: ${_currentOperatorLabel()}',
                          'Logged in Terminal Security Audit Trail',
                        ],
                      );
                    },
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: const Text(
                      'Unlock / Reset Failures',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Filter Chips for Audit Trail
          Row(
            children: [
              if (!isCompact) ...[
                const Text(
                  'Filter Security Events:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brown,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in [
                        'All',
                        'Sign-Ins & Logouts',
                        'Failed & Lockouts',
                        'Staff & RBAC Changes',
                      ]) ...[
                        _CompactFilterPill(
                          label: f,
                          selected: auditFilter == f,
                          onTap: () => ref
                              .read(usersAuditFilterProvider.notifier)
                              .state = f,
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Showing ${filteredLogs.length} event(s)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Audit Log Table Header + Rows
          Expanded(
            child: LayoutBuilder(
              builder: (context, auditConstraints) {
                final auditContent = Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFAF3EC),
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(12)),
                        border:
                            Border(bottom: BorderSide(color: Color(0xFFE5D5C5))),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              'TIMESTAMP & TERMINAL',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'SECURITY EVENT TYPE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'STAFF ACCOUNT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 6,
                            child: Text(
                              'AUDIT TRAIL MESSAGE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: AppColors.brown,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filteredLogs.isEmpty
                          ? const Center(
                              child: Text(
                                'No security audit entries match the selected filter.',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black54,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filteredLogs.length,
                              separatorBuilder: (_, __) => const Divider(
                                  height: 1, color: Color(0xFFF0E6DC)),
                              itemBuilder: (context, index) {
                                final log = filteredLogs[index];
                                final isWarn = log.eventType.isSecurityWarning;
                                final isAdminAct =
                                    log.eventType.isStaffAdminAction;
                                final badgeColor = isWarn
                                    ? const Color(0xFFC62828)
                                    : isAdminAct
                                        ? const Color(0xFF1565C0)
                                        : const Color(0xFF2E7D32);
                                final badgeBg = isWarn
                                    ? const Color(0xFFFFEBEE)
                                    : isAdminAct
                                        ? const Color(0xFFE3F2FD)
                                        : const Color(0xFFE8F5E9);

                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _formatUserDateTime(
                                                  log.timestamp),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.black87,
                                              ),
                                            ),
                                            Text(
                                              log.terminalId,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Colors.black54,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        flex: 3,
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: badgeBg,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              log.eventType.label.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w900,
                                                color: badgeColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                '@${log.username}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.maroon,
                                                ),
                                              ),
                                            ),
                                            if (log.role != null) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 5,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFF2E8DF),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  log.role!.label,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.brown,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        flex: 6,
                                        child: Text(
                                          log.message,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black87,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );

                if (auditConstraints.maxWidth < 700) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 740,
                      height: auditConstraints.maxHeight,
                      child: auditContent,
                    ),
                  );
                }
                return auditContent;
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _UserInspectorCard extends StatelessWidget {
  const _UserInspectorCard({
    required this.user,
    required this.isCurrentUser,
    required this.metrics,
    required this.onEdit,
    required this.onResetCredentials,
    required this.onCustomizePermissions,
    required this.onToggleStatus,
    required this.onDelete,
  });

  final AppUser user;
  final bool isCurrentUser;
  final _StaffPerformanceMetrics metrics;
  final VoidCallback onEdit;
  final VoidCallback onResetCredentials;
  final VoidCallback onCustomizePermissions;
  final VoidCallback onToggleStatus;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final roleAccent = _roleAccentColor(user.role);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF7).withValues(alpha: .97),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5D5C5)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Inspector Header
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF6EFEA),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(21),
              ),
              border: Border(
                bottom: BorderSide(
                  color: roleAccent.withValues(alpha: .25),
                ),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor:
                      user.active ? roleAccent : Colors.grey.shade500,
                  child: Text(
                    user.displayName.isNotEmpty
                        ? user.displayName[0].toUpperCase()
                        : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.leagueSpartan(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: AppColors.maroon,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: user.active
                                  ? const Color(0xFFE8F5E9)
                                  : const Color(0xFFFFEBEE),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              user.active ? 'ACTIVE' : 'SUSPENDED',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: user.active
                                    ? const Color(0xFF1B5E20)
                                    : const Color(0xFFB71C1C),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${user.username} • ${user.employeeCode} • ${user.role.label}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brown,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Inspector Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Shift & Contact Metadata
                  const Text(
                    'STAFF PROFILE & SHIFT ASSIGNMENT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.brown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFEADBCE)),
                    ),
                    child: Column(
                      children: [
                        _InspectorDetailRow(
                          icon: Icons.schedule_rounded,
                          label: 'Shift Schedule',
                          value: user.shiftSchedule,
                        ),
                        const SizedBox(height: 6),
                        _InspectorDetailRow(
                          icon: Icons.phone_outlined,
                          label: 'Contact No.',
                          value: user.contactNo.isEmpty
                              ? 'Not provided'
                              : user.contactNo,
                        ),
                        const SizedBox(height: 6),
                        _InspectorDetailRow(
                          icon: Icons.email_outlined,
                          label: 'Email',
                          value:
                              user.email.isEmpty ? 'Not provided' : user.email,
                        ),
                        const SizedBox(height: 6),
                        _InspectorDetailRow(
                          icon: Icons.dialpad_rounded,
                          label: 'Quick PIN Login',
                          value: user.pinEnabled
                              ? 'Enabled (4-Digit Keypad)'
                              : 'Disabled (Password Only)',
                        ),
                        const SizedBox(height: 6),
                        _InspectorDetailRow(
                          icon: Icons.login_rounded,
                          label: 'Last Terminal Sign-In',
                          value: user.lastLoginAt == null
                              ? 'Never signed in'
                              : '${_formatUserDateTime(user.lastLoginAt)} (${user.lastLoginMode?.label ?? "Auth"})',
                        ),
                        const SizedBox(height: 6),
                        _InspectorDetailRow(
                          icon: Icons.calendar_today_outlined,
                          label: 'Joined Roster',
                          value: _formatShortDate(user.createdAt),
                        ),
                        if (user.notes.isNotEmpty) ...[
                          const Divider(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.notes_rounded,
                                size: 15,
                                color: AppColors.brown,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  user.notes,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. POS Shift Attribution & Performance
                  const Text(
                    'POS SHIFT ATTRIBUTION & SALES METRICS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.brown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniMetricTile(
                          label: 'NET SALES',
                          value: formatPeso(metrics.netSalesCentavos),
                          color: AppColors.maroon,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniMetricTile(
                          label: 'RECEIPTS',
                          value: '${metrics.completedReceipts}',
                          color: const Color(0xFF2E7D32),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniMetricTile(
                          label: 'CUSTOM ORDERS',
                          value: '${metrics.customOrdersCount}',
                          color: const Color(0xFF1565C0),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 3. Effective RBAC Permissions
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'EFFECTIVE RBAC PERMISSIONS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: AppColors.brown,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: user.hasCustomPermissions
                              ? const Color(0xFFFFF3E0)
                              : const Color(0xFFF2E8DF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          user.hasCustomPermissions
                              ? 'CUSTOM OVERRIDE (${user.effectivePermissions.length})'
                              : '${user.role.label.toUpperCase()} DEFAULT (${user.effectivePermissions.length})',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: user.hasCustomPermissions
                                ? const Color(0xFFE65100)
                                : AppColors.brown,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in user.effectivePermissions)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE5D5C5)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 12,
                                color: Color(0xFF2E7D32),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                p.label,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: const BoxDecoration(
              color: Color(0xFFF6EFEA),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(21),
              ),
              border: Border(
                top: BorderSide(color: Color(0xFFE5D5C5)),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text(
                          'Edit Profile',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.maroon,
                          side: const BorderSide(color: AppColors.maroon),
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: onResetCredentials,
                        icon: const Icon(Icons.key_rounded, size: 16),
                        label: const Text(
                          'Password / PIN',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.brown,
                          side: const BorderSide(color: Color(0xFFD7C2AE)),
                          backgroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: onCustomizePermissions,
                        icon: const Icon(Icons.security_rounded, size: 15),
                        label: const Text(
                          'RBAC Permissions',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: user.active
                              ? const Color(0xFFC62828)
                              : const Color(0xFF2E7D32),
                          side: BorderSide(
                            color: user.active
                                ? const Color(0xFFEF9A9A)
                                : const Color(0xFFA5D6A7),
                          ),
                          backgroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: isCurrentUser ? null : onToggleStatus,
                        icon: Icon(
                          user.active
                              ? Icons.block_rounded
                              : Icons.check_circle_outline_rounded,
                          size: 15,
                        ),
                        label: Text(
                          user.active ? 'Suspend' : 'Activate',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    if (!isCurrentUser) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Delete Staff Account',
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFFFEBEE),
                          foregroundColor: const Color(0xFFC62828),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: onDelete,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserFormDialogResult {
  const _UserFormDialogResult({
    required this.user,
    required this.isNew,
  });

  final AppUser user;
  final bool isNew;
}

class _UserFormDialog extends ConsumerStatefulWidget {
  const _UserFormDialog({
    this.existingUser,
    required this.performedBy,
  });

  final AppUser? existingUser;
  final String performedBy;

  @override
  ConsumerState<_UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends ConsumerState<_UserFormDialog> {
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _shiftCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _pinCtrl;

  late UserRole _selectedRole;
  late bool _active;
  late bool _pinEnabled;
  bool _hidePassword = true;
  String? _errorText;

  bool get _isEditing => widget.existingUser != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingUser;
    _selectedRole = existing?.role ?? UserRole.cashier;
    _active = existing?.active ?? true;
    _pinEnabled = existing?.pinEnabled ?? true;

    _displayNameCtrl = TextEditingController(text: existing?.displayName ?? '');
    _usernameCtrl = TextEditingController(text: existing?.username ?? '');
    final defaultCode = existing?.employeeCode ??
        ref
            .read(authControllerProvider.notifier)
            .nextEmployeeCodeForRole(_selectedRole);
    _codeCtrl = TextEditingController(text: defaultCode);
    _contactCtrl = TextEditingController(text: existing?.contactNo ?? '');
    _emailCtrl = TextEditingController(text: existing?.email ?? '');
    _shiftCtrl = TextEditingController(
      text: existing?.shiftSchedule ?? _shiftPresets.first,
    );
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _passwordCtrl = TextEditingController();
    _pinCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _usernameCtrl.dispose();
    _codeCtrl.dispose();
    _contactCtrl.dispose();
    _emailCtrl.dispose();
    _shiftCtrl.dispose();
    _notesCtrl.dispose();
    _passwordCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _onRoleChanged(UserRole role) {
    setState(() {
      _selectedRole = role;
      if (!_isEditing) {
        _codeCtrl.text = ref
            .read(authControllerProvider.notifier)
            .nextEmployeeCodeForRole(role);
      }
    });
  }

  void _submit() {
    setState(() => _errorText = null);
    final authCtrl = ref.read(authControllerProvider.notifier);

    try {
      if (_isEditing) {
        final updated = authCtrl.updateUser(
          userId: widget.existingUser!.id,
          displayName: _displayNameCtrl.text,
          username: _usernameCtrl.text,
          role: _selectedRole,
          employeeCode: _codeCtrl.text,
          contactNo: _contactCtrl.text,
          email: _emailCtrl.text,
          shiftSchedule: _shiftCtrl.text,
          notes: _notesCtrl.text,
          active: _active,
          pinEnabled: _pinEnabled,
          performedBy: widget.performedBy,
        );
        Navigator.of(context).pop(
          _UserFormDialogResult(user: updated, isNew: false),
        );
      } else {
        final created = authCtrl.createUser(
          displayName: _displayNameCtrl.text,
          username: _usernameCtrl.text,
          role: _selectedRole,
          initialPassword: _passwordCtrl.text,
          initialPin: _pinCtrl.text,
          employeeCode: _codeCtrl.text,
          contactNo: _contactCtrl.text,
          email: _emailCtrl.text,
          shiftSchedule: _shiftCtrl.text,
          notes: _notesCtrl.text,
          active: _active,
          pinEnabled: _pinEnabled,
          performedBy: widget.performedBy,
        );
        Navigator.of(context).pop(
          _UserFormDialogResult(user: created, isNew: true),
        );
      }
    } on AuthException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompactModal = screenWidth < 620;

    return Dialog(
      backgroundColor: const Color(0xFFFFFBF7),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompactModal ? 12 : 32,
        vertical: isCompactModal ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isCompactModal ? 22 : 28),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.4),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isCompactModal ? 16 : 28,
            isCompactModal ? 16 : 22,
            isCompactModal ? 16 : 28,
            isCompactModal ? 14 : 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Modal Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: isCompactModal ? 38 : 44,
                    height: isCompactModal ? 38 : 44,
                    decoration: BoxDecoration(
                      color: AppColors.maroon.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _isEditing
                          ? Icons.manage_accounts_rounded
                          : Icons.person_add_alt_1_rounded,
                      color: AppColors.maroon,
                      size: isCompactModal ? 21 : 24,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing
                              ? 'Edit Staff Profile'
                              : 'Add New Staff Member',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: isCompactModal ? 22 : 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isEditing
                              ? 'Update role, shift assignment, contact info, or POS access status.'
                              : 'Create an encrypted POS employee account with Role-Based Access Control.',
                          style: TextStyle(
                            fontSize: isCompactModal ? 11.5 : 12.5,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_errorText != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEBEE),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFEF9A9A)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: Color(0xFFC62828),
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorText!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFB71C1C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Role Selection Cards
                      const Text(
                        'SELECT POS ROLE & ACCESS TIER',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                          color: AppColors.brown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final role in UserRole.values) ...[
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _onRoleChanged(role),
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isCompactModal ? 8 : 10,
                                    vertical: isCompactModal ? 10 : 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _selectedRole == role
                                        ? _roleSoftBgColor(role)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: _selectedRole == role
                                          ? _roleAccentColor(role)
                                          : const Color(0xFFE0D4C8),
                                      width: _selectedRole == role ? 1.8 : 1,
                                    ),
                                  ),
                                  child: isCompactModal
                                      ? Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              _roleIcon(role),
                                              color: _roleAccentColor(role),
                                              size: 20,
                                            ),
                                            const SizedBox(height: 4),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                role.label,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w900,
                                                  color: _roleAccentColor(role),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 1),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                '${role.permissions.length} perms',
                                                maxLines: 1,
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ),
                                          ],
                                        )
                                      : Row(
                                          children: [
                                            Icon(
                                              _roleIcon(role),
                                              color: _roleAccentColor(role),
                                              size: 20,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    role.label,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: _roleAccentColor(
                                                          role),
                                                    ),
                                                  ),
                                                  Text(
                                                    '${role.permissions.length} permissions',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 10.5,
                                                      color: Colors.black54,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                            if (role != UserRole.values.last)
                              const SizedBox(width: 8),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Display Name, Username, Employee Code
                      if (isCompactModal) ...[
                        TextField(
                          controller: _displayNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Full Name / Display Name *',
                            hintText: 'e.g. Bea Santos',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _usernameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Username *',
                                  hintText: 'bea.santos',
                                  prefixIcon:
                                      Icon(Icons.alternate_email_rounded),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _codeCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Staff Code *',
                                  hintText: 'CSH-003',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else
                        Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: TextField(
                                controller: _displayNameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Full Name / Display Name *',
                                  hintText: 'e.g. Bea Santos',
                                  prefixIcon:
                                      Icon(Icons.person_outline_rounded),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _usernameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Login Username *',
                                  hintText: 'e.g. bea.santos',
                                  prefixIcon:
                                      Icon(Icons.alternate_email_rounded),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _codeCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Employee Code *',
                                  hintText: 'CSH-003',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                ),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),

                      // Credentials Row (only when creating a new user)
                      if (!_isEditing) ...[
                        if (isCompactModal) ...[
                          TextField(
                            controller: _passwordCtrl,
                            obscureText: _hidePassword,
                            decoration: InputDecoration(
                              labelText: 'Initial Password (min 6 chars) *',
                              hintText: 'Enter initial password',
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _hidePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                    () => _hidePassword = !_hidePassword),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _pinCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            decoration: const InputDecoration(
                              labelText: '4-Digit Quick PIN *',
                              hintText: 'e.g. 4820',
                              prefixIcon: Icon(Icons.dialpad_rounded),
                            ),
                          ),
                        ] else
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _passwordCtrl,
                                  obscureText: _hidePassword,
                                  decoration: InputDecoration(
                                    labelText:
                                        'Initial Password (min 6 chars) *',
                                    hintText: 'Enter initial password',
                                    prefixIcon:
                                        const Icon(Icons.lock_outline_rounded),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _hidePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () => setState(() =>
                                          _hidePassword = !_hidePassword),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _pinCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(4),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: '4-Digit Quick PIN *',
                                    hintText: 'e.g. 4820',
                                    prefixIcon: Icon(Icons.dialpad_rounded),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 10),
                      ],

                      // Contact No & Email
                      if (isCompactModal) ...[
                        TextField(
                          controller: _contactCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Mobile / Contact Number',
                            hintText: '0917-555-0199',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _emailCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Email Address',
                            hintText: 'staff@auntielindas.ph',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                      ] else
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _contactCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Mobile / Contact Number',
                                  hintText: '0917-555-0199',
                                  prefixIcon: Icon(Icons.phone_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _emailCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Email Address',
                                  hintText: 'staff@auntielindas.ph',
                                  prefixIcon: Icon(Icons.email_outlined),
                                ),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),

                      // Shift Schedule + Quick Preset Chips
                      TextField(
                        controller: _shiftCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Assigned Shift Schedule',
                          prefixIcon: Icon(Icons.schedule_rounded),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final preset in _shiftPresets)
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: _shiftCtrl.text == preset
                                  ? const Color(0xFFFFF3E0)
                                  : const Color(0xFFF6EFEA),
                              label: Text(
                                preset,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.brown,
                                ),
                              ),
                              onPressed: () =>
                                  setState(() => _shiftCtrl.text = preset),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Notes
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Role Responsibilities / Staff Notes',
                          hintText:
                              'e.g. Morning counter cashier & GCash verifier',
                          prefixIcon: Icon(Icons.notes_rounded),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Toggles: Active Account & Quick PIN Enabled
                      Material(
                        color: const Color(0xFFF6EFEA),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: isCompactModal
                              ? Column(
                                  children: [
                                    SwitchListTile.adaptive(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      activeThumbColor:
                                          const Color(0xFF2E7D32),
                                      title: const Text(
                                        'Account Active',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.maroon,
                                        ),
                                      ),
                                      subtitle: const Text(
                                        'Allow terminal sign-in',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                      value: _active,
                                      onChanged: (v) =>
                                          setState(() => _active = v),
                                    ),
                                    const Divider(height: 4),
                                    SwitchListTile.adaptive(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      activeThumbColor: AppColors.maroon,
                                      title: const Text(
                                        'Quick PIN Login',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.maroon,
                                        ),
                                      ),
                                      subtitle: const Text(
                                        'Show on 4-digit keypad',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                      value: _pinEnabled,
                                      onChanged: (v) =>
                                          setState(() => _pinEnabled = v),
                                    ),
                                  ],
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      child: SwitchListTile.adaptive(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        activeThumbColor:
                                            const Color(0xFF2E7D32),
                                        title: const Text(
                                          'Account Active',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                        subtitle: const Text(
                                          'Allow terminal sign-in',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                        value: _active,
                                        onChanged: (v) =>
                                            setState(() => _active = v),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: SwitchListTile.adaptive(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        activeThumbColor: AppColors.maroon,
                                        title: const Text(
                                          'Quick PIN Login',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                        subtitle: const Text(
                                          'Show on 4-digit keypad',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                        value: _pinEnabled,
                                        onChanged: (v) =>
                                            setState(() => _pinEnabled = v),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Action Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: Size(isCompactModal ? 0 : 180, 46),
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompactModal ? 16 : 20,
                        ),
                        backgroundColor: AppColors.maroon,
                      ),
                      onPressed: _submit,
                      icon: Icon(
                        _isEditing
                            ? Icons.save_outlined
                            : Icons.check_circle_outline_rounded,
                        size: 19,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _isEditing
                              ? 'Save Profile Changes'
                              : 'Create Staff Account',
                          style: TextStyle(
                            fontSize: isCompactModal ? 14 : 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResetCredentialsResult {
  const _ResetCredentialsResult({
    required this.user,
    required this.summaryLabel,
  });

  final AppUser user;
  final String summaryLabel;
}

class _ResetCredentialsDialog extends ConsumerStatefulWidget {
  const _ResetCredentialsDialog({
    required this.user,
    required this.performedBy,
  });

  final AppUser user;
  final String performedBy;

  @override
  ConsumerState<_ResetCredentialsDialog> createState() =>
      _ResetCredentialsDialogState();
}

class _ResetCredentialsDialogState
    extends ConsumerState<_ResetCredentialsDialog> {
  final _newPassCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  late bool _pinEnabled;
  bool _hidePass = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _pinEnabled = widget.user.pinEnabled;
  }

  @override
  void dispose() {
    _newPassCtrl.dispose();
    _newPinCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _errorText = null);
    final pass = _newPassCtrl.text.trim();
    final pin = _newPinCtrl.text.trim();

    try {
      final updated =
          ref.read(authControllerProvider.notifier).resetUserCredentials(
                userId: widget.user.id,
                newPassword: pass.isEmpty ? null : pass,
                newPin: pin.isEmpty ? null : pin,
                pinEnabled: _pinEnabled,
                performedBy: widget.performedBy,
              );

      final parts = <String>[
        if (pass.isNotEmpty) 'Password Re-Hashed',
        if (pin.isNotEmpty) '4-Digit PIN Reset',
        if (pass.isEmpty && pin.isEmpty)
          (_pinEnabled ? 'Quick PIN Enabled' : 'Quick PIN Disabled'),
      ];

      Navigator.of(context).pop(
        _ResetCredentialsResult(
          user: updated,
          summaryLabel: parts.join(' & '),
        ),
      );
    } on AuthException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompactModal = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      backgroundColor: const Color(0xFFFFFBF7),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompactModal ? 12 : 32,
        vertical: isCompactModal ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.4),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isCompactModal ? 16 : 26,
            isCompactModal ? 18 : 24,
            isCompactModal ? 16 : 26,
            isCompactModal ? 16 : 22,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.maroon.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.key_rounded,
                      color: AppColors.maroon,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reset Password & Quick PIN',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: isCompactModal ? 21 : 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.user.displayName} (@${widget.user.username} • ${widget.user.employeeCode})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.brown,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_errorText != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB71C1C),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _newPassCtrl,
                obscureText: _hidePass,
                decoration: InputDecoration(
                  labelText: 'New Password (leave blank to keep)',
                  hintText: 'At least 6 characters',
                  prefixIcon: const Icon(Icons.lock_reset_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _hidePass
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _hidePass = !_hidePass),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _newPinCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  labelText: 'New 4-Digit Quick PIN (leave blank to keep)',
                  hintText: 'Exact 4-digit numeric PIN',
                  prefixIcon: Icon(Icons.dialpad_rounded),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                dense: true,
                activeThumbColor: AppColors.maroon,
                title: const Text(
                  'Enable 4-Digit Quick PIN Sign-In',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                subtitle: const Text(
                  'Allow this employee to sign in from the touch keypad',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: _pinEnabled,
                onChanged: (v) => setState(() => _pinEnabled = v),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: Size(isCompactModal ? 0 : 170, 44),
                        backgroundColor: AppColors.maroon,
                      ),
                      onPressed: _submit,
                      icon: const Icon(Icons.verified_user_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Update Credentials',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserPermissionsDialog extends ConsumerStatefulWidget {
  const _UserPermissionsDialog({
    required this.user,
    required this.performedBy,
  });

  final AppUser user;
  final String performedBy;

  @override
  ConsumerState<_UserPermissionsDialog> createState() =>
      _UserPermissionsDialogState();
}

class _UserPermissionsDialogState
    extends ConsumerState<_UserPermissionsDialog> {
  late Set<Permission> _selectedPerms;
  late bool _useCustomOverride;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _useCustomOverride = widget.user.hasCustomPermissions;
    _selectedPerms = Set<Permission>.from(widget.user.effectivePermissions);
  }

  void _save() {
    setState(() => _errorText = null);
    try {
      final updated =
          ref.read(authControllerProvider.notifier).updateUserPermissions(
                widget.user.id,
                customPermissions: _useCustomOverride ? _selectedPerms : null,
                performedBy: widget.performedBy,
              );
      Navigator.of(context).pop(updated);
    } on AuthException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompactModal = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      backgroundColor: const Color(0xFFFFFBF7),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompactModal ? 12 : 32,
        vertical: isCompactModal ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.4),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isCompactModal ? 16 : 26,
            isCompactModal ? 18 : 22,
            isCompactModal ? 16 : 26,
            isCompactModal ? 14 : 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.security_rounded,
                    color: AppColors.maroon,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Configure RBAC Permissions',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: isCompactModal ? 21 : 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.user.displayName} • ${widget.user.role.label} (${widget.user.employeeCode})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.brown,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_errorText != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB71C1C),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                dense: true,
                activeThumbColor: AppColors.maroon,
                title: const Text(
                  'Use Granular Staff Permission Override',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                subtitle: Text(
                  _useCustomOverride
                      ? 'Custom permissions active (${_selectedPerms.length} selected)'
                      : 'Inheriting standard ${widget.user.role.label} role permissions (${widget.user.role.permissions.length})',
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: _useCustomOverride,
                onChanged: (v) {
                  setState(() {
                    _useCustomOverride = v;
                    if (!v) {
                      _selectedPerms = Set<Permission>.from(
                        widget.user.role.permissions,
                      );
                    }
                  });
                },
              ),
              const Divider(),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final perm in Permission.values)
                        CheckboxListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 4),
                          activeColor: AppColors.maroon,
                          value: _selectedPerms.contains(perm),
                          onChanged: _useCustomOverride
                              ? (checked) {
                                  setState(() {
                                    if (checked == true) {
                                      _selectedPerms.add(perm);
                                    } else {
                                      _selectedPerms.remove(perm);
                                    }
                                  });
                                }
                              : null,
                          title: Text(
                            perm.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.maroon,
                            ),
                          ),
                          subtitle: Text(
                            perm.description,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: Size(isCompactModal ? 0 : 170, 44),
                        backgroundColor: AppColors.maroon,
                      ),
                      onPressed: _save,
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Save Permissions',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToggleUserStatusDialog extends ConsumerStatefulWidget {
  const _ToggleUserStatusDialog({
    required this.user,
    required this.performedBy,
  });

  final AppUser user;
  final String performedBy;

  @override
  ConsumerState<_ToggleUserStatusDialog> createState() =>
      _ToggleUserStatusDialogState();
}

class _ToggleUserStatusDialogState
    extends ConsumerState<_ToggleUserStatusDialog> {
  final _reasonCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _confirm() {
    try {
      final updated =
          ref.read(authControllerProvider.notifier).toggleUserActiveStatus(
                widget.user.id,
                performedBy: widget.performedBy,
                reason: _reasonCtrl.text,
              );
      Navigator.of(context).pop(updated);
    } on AuthException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final willSuspend = widget.user.active;
    final isCompactModal = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      backgroundColor: const Color(0xFFFFFBF7),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompactModal ? 12 : 32,
        vertical: isCompactModal ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isCompactModal ? 18 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                willSuspend
                    ? 'Suspend ${widget.user.displayName}?'
                    : 'Activate ${widget.user.displayName}?',
                style: GoogleFonts.leagueSpartan(
                  fontSize: isCompactModal ? 22 : 24,
                  fontWeight: FontWeight.w800,
                  color: willSuspend
                      ? const Color(0xFFC62828)
                      : const Color(0xFF2E7D32),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                willSuspend
                    ? 'Suspending this account immediately blocks POS terminal sign-in (both Password & Quick PIN) while preserving historical sales receipts.'
                    : 'Activating this account restores POS terminal sign-in permissions for ${widget.user.displayName}.',
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFC62828),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Audit Note / Reason (Optional)',
                  hintText: 'e.g. On leave / Shift rotation',
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: Size(isCompactModal ? 0 : 150, 44),
                        backgroundColor: willSuspend
                            ? const Color(0xFFC62828)
                            : const Color(0xFF2E7D32),
                      ),
                      onPressed: _confirm,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          willSuspend ? 'Suspend Account' : 'Activate Account',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteUserConfirmDialog extends ConsumerStatefulWidget {
  const _DeleteUserConfirmDialog({
    required this.user,
    required this.performedBy,
  });

  final AppUser user;
  final String performedBy;

  @override
  ConsumerState<_DeleteUserConfirmDialog> createState() =>
      _DeleteUserConfirmDialogState();
}

class _DeleteUserConfirmDialogState
    extends ConsumerState<_DeleteUserConfirmDialog> {
  String? _errorText;

  void _confirm() {
    try {
      final ok = ref.read(authControllerProvider.notifier).deleteUser(
            widget.user.id,
            performedBy: widget.performedBy,
          );
      Navigator.of(context).pop(ok);
    } on AuthException catch (e) {
      setState(() => _errorText = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompactModal = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      backgroundColor: const Color(0xFFFFFBF7),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompactModal ? 12 : 32,
        vertical: isCompactModal ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isCompactModal ? 18 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Remove ${widget.user.displayName}?',
                style: GoogleFonts.leagueSpartan(
                  fontSize: isCompactModal ? 22 : 24,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFC62828),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'This permanently removes @${widget.user.username} (${widget.user.employeeCode}) from the POS staff roster. Historical receipt attributions are preserved.',
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFC62828),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: Size(isCompactModal ? 0 : 150, 44),
                        backgroundColor: const Color(0xFFC62828),
                      ),
                      onPressed: _confirm,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Remove Account',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderStatusPill extends StatelessWidget {
  const _HeaderStatusPill({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? Colors.white : color.withValues(alpha: .88),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.white38,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? color : Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _UserKpiCard extends StatelessWidget {
  const _UserKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF7).withValues(alpha: .96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5D5C5)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accentColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: AppColors.brown,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.leagueSpartan(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceTabButton extends StatelessWidget {
  const _WorkspaceTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.maroon : const Color(0xFFF6EFEA),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : AppColors.maroon,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : AppColors.maroon,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: .2)
                    : Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$badgeCount',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.brown,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactFilterPill extends StatelessWidget {
  const _CompactFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? AppColors.maroon;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? activeColor : const Color(0xFFD7C2AE),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : AppColors.brown,
          ),
        ),
      ),
    );
  }
}

class _InspectorDetailRow extends StatelessWidget {
  const _InspectorDetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.brown),
        const SizedBox(width: 8),
        Text(
          '$label:',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Colors.black54,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  const _MiniMetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEADBCE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MatrixPermissionBadge extends StatelessWidget {
  const _MatrixPermissionBadge({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: granted ? const Color(0xFFE8F5E9) : const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            granted ? Icons.check_circle_rounded : Icons.remove_circle_outline,
            size: 13,
            color: granted ? const Color(0xFF2E7D32) : Colors.black38,
          ),
          const SizedBox(width: 4),
          Text(
            granted ? 'GRANTED' : 'RESTRICTED',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: granted ? const Color(0xFF1B5E20) : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }
}
