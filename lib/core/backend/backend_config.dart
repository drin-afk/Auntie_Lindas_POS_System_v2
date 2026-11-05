/// Backend & Cloud Synchronization Configuration for Auntie Linda's POS.
///
/// Credentials can be provided either at compile-time via `--dart-define` /
/// `--dart-define-from-file=.env.json` OR configured at runtime inside the
/// mobile/tablet app via the Cloud Sync Settings modal (persisted locally).
class BackendConfig {
  const BackendConfig({
    this.supabaseUrl = const String.fromEnvironment('SUPABASE_URL'),
    this.supabaseAnonKey = const String.fromEnvironment('SUPABASE_ANON_KEY'),
    this.storeId = const String.fromEnvironment(
      'POS_STORE_ID',
      defaultValue: 'auntie-linda-main',
    ),
    this.terminalId = const String.fromEnvironment(
      'POS_TERMINAL_ID',
      defaultValue: 'POS-TERM-01',
    ),
    this.storeTimezone = const String.fromEnvironment(
      'STORE_TIMEZONE',
      defaultValue: 'Asia/Manila',
    ),
    this.currencyCode = const String.fromEnvironment(
      'STORE_CURRENCY',
      defaultValue: 'PHP',
    ),
    this.autoSyncEnabled = true,
  });

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String storeId;
  final String terminalId;
  final String storeTimezone;
  final String currencyCode;
  final bool autoSyncEnabled;

  /// True when valid Supabase endpoint and anonymous key are provided.
  bool get isCloudConfigured =>
      supabaseUrl.trim().isNotEmpty &&
      supabaseUrl.trim().startsWith('http') &&
      supabaseAnonKey.trim().isNotEmpty;

  /// Normalized base REST v1 URL for Supabase PostgREST & RPC calls.
  String get restBaseUrl {
    final trimmed = supabaseUrl.trim();
    if (trimmed.endsWith('/')) {
      return '${trimmed.substring(0, trimmed.length - 1)}/rest/v1';
    }
    return '$trimmed/rest/v1';
  }

  BackendConfig copyWith({
    String? supabaseUrl,
    String? supabaseAnonKey,
    String? storeId,
    String? terminalId,
    String? storeTimezone,
    String? currencyCode,
    bool? autoSyncEnabled,
  }) {
    return BackendConfig(
      supabaseUrl: supabaseUrl ?? this.supabaseUrl,
      supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      storeId: storeId ?? this.storeId,
      terminalId: terminalId ?? this.terminalId,
      storeTimezone: storeTimezone ?? this.storeTimezone,
      currencyCode: currencyCode ?? this.currencyCode,
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'supabaseUrl': supabaseUrl.trim(),
        'supabaseAnonKey': supabaseAnonKey.trim(),
        'storeId': storeId.trim().isEmpty ? 'auntie-linda-main' : storeId.trim(),
        'terminalId':
            terminalId.trim().isEmpty ? 'POS-TERM-01' : terminalId.trim(),
        'storeTimezone': storeTimezone,
        'currencyCode': currencyCode,
        'autoSyncEnabled': autoSyncEnabled,
      };

  factory BackendConfig.fromJson(Map<String, dynamic> json) {
    const fallback = BackendConfig();
    final url = (json['supabaseUrl'] as String?)?.trim() ?? '';
    final key = (json['supabaseAnonKey'] as String?)?.trim() ?? '';
    final store = (json['storeId'] as String?)?.trim() ?? '';
    final term = (json['terminalId'] as String?)?.trim() ?? '';
    return BackendConfig(
      supabaseUrl: url.isNotEmpty ? url : fallback.supabaseUrl,
      supabaseAnonKey: key.isNotEmpty ? key : fallback.supabaseAnonKey,
      storeId: store.isNotEmpty ? store : fallback.storeId,
      terminalId: term.isNotEmpty ? term : fallback.terminalId,
      storeTimezone:
          (json['storeTimezone'] as String?) ?? fallback.storeTimezone,
      currencyCode: (json['currencyCode'] as String?) ?? fallback.currencyCode,
      autoSyncEnabled: (json['autoSyncEnabled'] as bool?) ?? true,
    );
  }
}
