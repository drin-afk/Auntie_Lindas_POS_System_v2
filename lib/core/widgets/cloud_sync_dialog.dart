import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../features/cart/presentation/cart_controller.dart';
import '../backend/backend_config.dart';
import '../backend/pos_sync_controller.dart';
import '../theme/app_theme.dart';

const String _quickSetupSupabaseSql = '''
CREATE TABLE IF NOT EXISTS public.pos_cloud_snapshots (
  store_id   TEXT PRIMARY KEY,
  payload    JSONB NOT NULL,
  updated_by TEXT NOT NULL DEFAULT 'POS-TERM-01',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.pos_cloud_snapshots ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow POS terminals and Remote Admin cloud snapshot sync"
  ON public.pos_cloud_snapshots;
CREATE POLICY "Allow POS terminals and Remote Admin cloud snapshot sync"
  ON public.pos_cloud_snapshots
  FOR ALL
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);
''';

/// Compact, interactive status pill that displays the live Cloud Sync status
/// ("Cloud Live • Auto-Sync" or "Local Mode • Connect Cloud") and opens
/// [showCloudSyncSettingsDialog] when tapped.
class CloudSyncStatusPill extends ConsumerWidget {
  const CloudSyncStatusPill({
    super.key,
    this.compact = false,
    this.iconOnly = false,
    this.visible = false,
  });

  final bool compact;
  final bool iconOnly;
  final bool visible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(posSyncProvider);
    if (!visible) {
      return const SizedBox.shrink();
    }
    final isConfigured = syncState.isCloudConfigured;
    final hasError = syncState.lastSyncError != null &&
        syncState.lastSyncError!.trim().isNotEmpty;

    final Color dotColor;
    final IconData iconData;
    final String label;

    if (syncState.isSyncing) {
      dotColor = const Color(0xFF64B5F6);
      iconData = Icons.sync_rounded;
      label = compact ? 'Sync' : 'Syncing Cloud';
    } else if (!isConfigured) {
      dotColor = const Color(0xFFFFB74D);
      iconData = Icons.cloud_off_rounded;
      label = compact ? 'Local' : 'Local Mode';
    } else if (hasError) {
      dotColor = const Color(0xFFFFB74D);
      iconData = Icons.cloud_queue_rounded;
      label = compact ? 'Auto' : 'Auto-Sync';
    } else {
      dotColor = const Color(0xFF81C784);
      iconData = Icons.cloud_done_rounded;
      label = compact ? 'Live' : 'Cloud Live';
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.lightImpact();
          showCloudSyncSettingsDialog(context);
        },
        child: Tooltip(
          message: 'Remote Admin & Multi-Phone Cloud Sync Settings',
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: iconOnly ? 9 : (compact ? 9 : 12),
              vertical: compact ? 6 : 7,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isConfigured && !hasError
                    ? const Color(0xFF81C784).withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.24),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(iconData, color: dotColor, size: compact ? 15 : 16),
                const SizedBox(width: 5),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!iconOnly) ...[
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showCloudSyncSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _CloudSyncSettingsDialog(),
  );
}

class _CloudSyncSettingsDialog extends ConsumerStatefulWidget {
  const _CloudSyncSettingsDialog();

  @override
  ConsumerState<_CloudSyncSettingsDialog> createState() =>
      _CloudSyncSettingsDialogState();
}

class _CloudSyncSettingsDialogState
    extends ConsumerState<_CloudSyncSettingsDialog> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _anonKeyCtrl;
  late final TextEditingController _storeIdCtrl;
  late final TextEditingController _terminalIdCtrl;
  bool _autoSync = true;
  bool _hideAnonKey = true;
  String? _feedbackBanner;
  bool _isSuccessBanner = true;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(posSyncProvider).config;
    _urlCtrl = TextEditingController(text: cfg.supabaseUrl);
    _anonKeyCtrl = TextEditingController(text: cfg.supabaseAnonKey);
    _storeIdCtrl = TextEditingController(
      text: cfg.storeId.isEmpty ? 'auntie-linda-main' : cfg.storeId,
    );
    _terminalIdCtrl = TextEditingController(
      text: cfg.terminalId.isEmpty ? 'POS-TERM-01' : cfg.terminalId,
    );
    _autoSync = cfg.autoSyncEnabled;
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _anonKeyCtrl.dispose();
    _storeIdCtrl.dispose();
    _terminalIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndSyncNow() async {
    FocusScope.of(context).unfocus();
    final nextCfg = BackendConfig(
      supabaseUrl: _urlCtrl.text.trim(),
      supabaseAnonKey: _anonKeyCtrl.text.trim(),
      storeId: _storeIdCtrl.text.trim().isEmpty
          ? 'auntie-linda-main'
          : _storeIdCtrl.text.trim(),
      terminalId: _terminalIdCtrl.text.trim().isEmpty
          ? 'POS-TERM-01'
          : _terminalIdCtrl.text.trim(),
      autoSyncEnabled: _autoSync,
    );

    setState(() {
      _feedbackBanner = null;
    });

    final ok = await ref
        .read(posSyncProvider.notifier)
        .updateCloudConfig(nextCfg);
    if (!mounted) return;
    final syncState = ref.read(posSyncProvider);
    final txnCount = ref.read(transactionsProvider).length;

    setState(() {
      _isSuccessBanner = ok;
      _feedbackBanner = ok
          ? 'Automatic Cloud Sync Active! $txnCount store transaction(s) synced across devices.'
          : (syncState.lastSyncError ??
              'Saved! Will automatically sync as soon as internet is reachable.');
    });
  }

  Future<void> _manualSyncNow() async {
    setState(() => _feedbackBanner = null);
    final ok = await ref.read(posSyncProvider.notifier).syncNow();
    if (!mounted) return;
    final syncState = ref.read(posSyncProvider);
    final txnCount = ref.read(transactionsProvider).length;
    setState(() {
      _isSuccessBanner = ok;
      _feedbackBanner = ok
          ? 'Pulled & merged latest cloud data ($txnCount total transactions).'
          : (syncState.lastSyncError ?? 'Cloud sync failed.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(posSyncProvider);
    final txnCount = ref.watch(transactionsProvider).length;

    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.maroon.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.cloud_sync_rounded,
                      color: AppColors.maroon,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Remote Admin & Multi-Phone Cloud Sync',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Monitor store transactions live from anywhere over the internet',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Live Status Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: syncState.isCloudConfigured
                      ? const Color(0xFFE8F5E9)
                      : const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: syncState.isCloudConfigured
                        ? const Color(0xFF81C784)
                        : const Color(0xFFFFB74D),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          syncState.isCloudConfigured
                              ? Icons.verified_rounded
                              : Icons.info_outline_rounded,
                          size: 18,
                          color: syncState.isCloudConfigured
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFFE65100),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            syncState.statusLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: syncState.isCloudConfigured
                                  ? const Color(0xFF1B5E20)
                                  : const Color(0xFFE65100),
                            ),
                          ),
                        ),
                        Text(
                          '$txnCount Txns Loaded',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    if (syncState.lastSyncedAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Last Cloud Sync: ${syncState.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${syncState.lastSyncedAt!.minute.toString().padLeft(2, '0')}:${syncState.lastSyncedAt!.second.toString().padLeft(2, '0')}'
                        '${syncState.lastRemoteTerminalId != null ? " • Updated by ${syncState.lastRemoteTerminalId}" : ""}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.black54,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (_feedbackBanner != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _isSuccessBanner
                        ? const Color(0xFFE8F5E9)
                        : const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _isSuccessBanner
                          ? const Color(0xFF4CAF50)
                          : const Color(0xFFE53935),
                    ),
                  ),
                  child: Text(
                    _feedbackBanner!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _isSuccessBanner
                          ? const Color(0xFF1B5E20)
                          : const Color(0xFFB71C1C),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // Zero-Setup Automatic Cloud Relay Explanation
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          color: Color(0xFF2E7D32),
                          size: 19,
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Zero-Setup Automatic Internet Sync (Active by Default!)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1B5E20),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Both phones automatically sync over the internet using the Shared Store ID below ("auntie-linda-main") — no account sign-up, no SQL setup, and no API keys required! Just keep both phones connected to Wi-Fi or mobile data.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.black87,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Store ID & Terminal Label
              const Text(
                'Shared Store ID (Must match on Store Phone & Admin Phone)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _storeIdCtrl,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Shared Store ID',
                        hintText: 'auntie-linda-main',
                        prefixIcon:
                            const Icon(Icons.storefront_rounded, size: 18),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _terminalIdCtrl,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'This Phone Label',
                        hintText: 'ADMIN-PHONE or STORE-POS',
                        prefixIcon:
                            const Icon(Icons.phone_android_rounded, size: 18),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Optional Advanced Supabase ExpansionTile
              Theme(
                data: Theme.of(context).copyWith(
                  dividerColor: Colors.transparent,
                ),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  title: const Text(
                    'Advanced: Custom Supabase Database (Optional)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.black54,
                    ),
                  ),
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Leave blank to use the built-in Zero-Setup Cloud Relay, or paste your own Supabase URL & Anon Key:',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                              const ClipboardData(text: _quickSetupSupabaseSql),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'SQL copied! Paste & Run it in your Supabase SQL Editor.',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 14),
                          label: const Text(
                            'Copy SQL',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _urlCtrl,
                      autocorrect: false,
                      keyboardType: TextInputType.url,
                      style: const TextStyle(fontSize: 12.5),
                      decoration: InputDecoration(
                        labelText: 'Supabase Project URL (Optional)',
                        hintText: 'https://your-project-id.supabase.co',
                        prefixIcon: const Icon(Icons.link_rounded, size: 18),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _anonKeyCtrl,
                      obscureText: _hideAnonKey,
                      autocorrect: false,
                      style: const TextStyle(fontSize: 12.5),
                      decoration: InputDecoration(
                        labelText: 'Supabase Anon Key (Optional)',
                        hintText: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...',
                        prefixIcon: const Icon(Icons.vpn_key_rounded, size: 18),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _hideAnonKey = !_hideAnonKey),
                          icon: Icon(
                            _hideAnonKey
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                            size: 18,
                          ),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: AppColors.maroon,
                title: const Text(
                  'Auto-Sync Every 8 Seconds in Background',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: const Text(
                  'Automatically pushes store sales and pulls live updates on your Admin phone',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: _autoSync,
                onChanged: (v) => setState(() => _autoSync = v),
              ),
              const SizedBox(height: 12),

              // Actions
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (syncState.isCloudConfigured)
                    OutlinedButton.icon(
                      onPressed: syncState.isSyncing ? null : _manualSyncNow,
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Pull & Push Now'),
                    ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.maroon,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: syncState.isSyncing ? null : _saveAndSyncNow,
                    icon: syncState.isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: Text(
                      syncState.isSyncing
                          ? 'Syncing...'
                          : 'Save & Connect Cloud',
                      style: const TextStyle(fontWeight: FontWeight.w800),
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
