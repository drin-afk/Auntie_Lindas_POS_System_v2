import 'dart:convert';
import 'dart:io';

import 'backend_config.dart';
import 'sync_outbox_item.dart';

/// Result of dispatching a single [SyncOutboxItem] to the backend.
class SyncDispatchResult {
  const SyncDispatchResult.success({this.responsePayload})
      : isSuccess = true,
        errorMessage = null;

  const SyncDispatchResult.failure(this.errorMessage)
      : isSuccess = false,
        responsePayload = null;

  final bool isSuccess;
  final String? errorMessage;
  final Map<String, dynamic>? responsePayload;
}

/// Result of pulling the store-wide cloud snapshot from Supabase.
class CloudSnapshotPullResult {
  const CloudSnapshotPullResult({
    required this.isSuccess,
    this.snapshot,
    this.updatedAt,
    this.updatedBy,
    this.errorMessage,
  });

  final bool isSuccess;
  final PosLocalSnapshot? snapshot;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? errorMessage;
}

/// Optional custom transport signature for deterministic testing.
typedef PosRemoteTransport = Future<SyncDispatchResult> Function(
  SyncOutboxItem item,
);

/// Supabase PostgreSQL & Zero-Setup Cloud Relay Gateway for Auntie Linda's POS.
///
/// Supports two automatic cloud transport modes:
/// 1. **Zero-Setup Default Cloud Relay (`jsonblob.com` HTTPS API):** Works
///    immediately out-of-the-box whenever the phone has internet access—zero
///    registration, zero API keys, and zero SQL setup required. Both the Store
///    Phone and the Remote Admin Phone automatically sync using a shared
///    6-character Store Sync Code (or automatic cloud provisioning).
/// 2. **Enterprise Supabase PostgreSQL Mode:** Used automatically whenever a
///    `https://....supabase.co` URL and Anon Key are provided.
class SupabasePosGateway {
  SupabasePosGateway({
    this.config = const BackendConfig(),
    PosRemoteTransport? customTransport,
  }) : _customTransport = customTransport;

  final BackendConfig config;
  final PosRemoteTransport? _customTransport;

  static const String defaultRelayBaseUrl = 'https://jsonblob.com/api/jsonBlob';

  bool get isSupabaseConfigured =>
      config.supabaseUrl.trim().isNotEmpty &&
      config.supabaseUrl.trim().startsWith('http') &&
      config.supabaseAnonKey.trim().isNotEmpty;

  bool get hasCustomTransport => _customTransport != null;

  /// True when either custom test transport, Supabase, or the zero-setup
  /// built-in internet relay is enabled.
  bool get isCloudConfigured =>
      _customTransport != null ||
      isSupabaseConfigured ||
      config.autoSyncEnabled;

  SupabasePosGateway copyWithConfig(BackendConfig nextConfig) {
    return SupabasePosGateway(
      config: nextConfig,
      customTransport: _customTransport,
    );
  }

  /// Pushes the merged store snapshot (`PosLocalSnapshot`) to the cloud
  /// (either Supabase `pos_cloud_snapshots` OR the zero-setup HTTPS Cloud Relay
  /// if Supabase credentials are not set).
  Future<SyncDispatchResult> pushCloudSnapshot(
    PosLocalSnapshot snapshot, {
    String? accessToken,
    String? updatedBy,
  }) async {
    if (!isSupabaseConfigured) {
      return _pushZeroSetupRelaySnapshot(
        snapshot,
        updatedBy: updatedBy,
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        '${config.restBaseUrl}/pos_cloud_snapshots?on_conflict=store_id',
      );
      final request = await client.openUrl('POST', uri);
      final token = (accessToken != null && accessToken.trim().isNotEmpty)
          ? accessToken.trim()
          : config.supabaseAnonKey.trim();

      request.headers.set('apikey', config.supabaseAnonKey.trim());
      request.headers.set('Authorization', 'Bearer $token');
      request.headers.set('Content-Type', 'application/json; charset=utf-8');
      request.headers.set(
        'Prefer',
        'resolution=merge-duplicates,return=representation',
      );

      final bodyData = <String, dynamic>{
        'store_id': config.storeId.trim().isEmpty
            ? 'auntie-linda-main'
            : config.storeId.trim(),
        'payload': snapshot.toJson(),
        'updated_by': updatedBy ?? config.terminalId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      final encoded = utf8.encode(jsonEncode(bodyData));
      request.contentLength = encoded.length;
      request.add(encoded);

      final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
      final responseBody = await response.transform(utf8.decoder).join();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const SyncDispatchResult.success();
      }

      return SyncDispatchResult.failure(
        'HTTP ${response.statusCode}: ${responseBody.isEmpty ? "Cloud push failed" : responseBody}',
      );
    } catch (e) {
      return SyncDispatchResult.failure(e.toString());
    } finally {
      client.close(force: true);
    }
  }

  /// Pulls the latest store-wide snapshot from either Supabase OR the
  /// zero-setup HTTPS Cloud Relay so a remote Admin phone automatically
  /// receives transactions recorded at the store.
  Future<CloudSnapshotPullResult> pullCloudSnapshot({
    String? accessToken,
  }) async {
    if (!isSupabaseConfigured) {
      return _pullZeroSetupRelaySnapshot();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final resolvedStoreId = Uri.encodeQueryComponent(
        config.storeId.trim().isEmpty
            ? 'auntie-linda-main'
            : config.storeId.trim(),
      );
      final uri = Uri.parse(
        '${config.restBaseUrl}/pos_cloud_snapshots?store_id=eq.$resolvedStoreId&select=payload,updated_at,updated_by&limit=1',
      );
      final request = await client.openUrl('GET', uri);
      final token = (accessToken != null && accessToken.trim().isNotEmpty)
          ? accessToken.trim()
          : config.supabaseAnonKey.trim();

      request.headers.set('apikey', config.supabaseAnonKey.trim());
      request.headers.set('Authorization', 'Bearer $token');
      request.headers.set('Accept', 'application/json');

      final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
      final responseBody = await response.transform(utf8.decoder).join();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (responseBody.trim().isEmpty) {
          return const CloudSnapshotPullResult(isSuccess: true);
        }
        final decoded = jsonDecode(responseBody);
        if (decoded is List && decoded.isNotEmpty) {
          final row = decoded.first;
          if (row is Map<String, dynamic>) {
            final payload = row['payload'];
            if (payload is Map<String, dynamic>) {
              final snap = PosLocalSnapshot.fromJson(payload);
              final updatedAt = DateTime.tryParse(
                row['updated_at'] as String? ?? '',
              );
              final updatedBy = row['updated_by'] as String?;
              return CloudSnapshotPullResult(
                isSuccess: true,
                snapshot: snap,
                updatedAt: updatedAt,
                updatedBy: updatedBy,
              );
            }
          }
        }
        return const CloudSnapshotPullResult(isSuccess: true);
      }

      return CloudSnapshotPullResult(
        isSuccess: false,
        errorMessage:
            'HTTP ${response.statusCode}: ${responseBody.isEmpty ? "Cloud pull failed" : responseBody}',
      );
    } catch (e) {
      return CloudSnapshotPullResult(
        isSuccess: false,
        errorMessage: e.toString(),
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Zero-setup cloud relay push using `ntfy.sh` public JSON pub/sub topic
  /// (`https://ntfy.sh/<topic>`) so any two phones using the same Store ID
  /// (default: `auntie-linda-main`) automatically sync over the internet with
  /// ZERO account creation, ZERO API keys, and ZERO configuration!
  String get _relayChannelTopic {
    final raw = config.storeId.trim().isEmpty
        ? 'auntie-linda-main'
        : config.storeId.trim().toLowerCase();
    final sanitized = raw.replaceAll(RegExp(r'[^a-z0-9_-]'), '-');
    return 'auntie_linda_pos_v2_$sanitized';
  }

  Future<SyncDispatchResult> _pushZeroSetupRelaySnapshot(
    PosLocalSnapshot snapshot, {
    String? updatedBy,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse('https://ntfy.sh/$_relayChannelTopic');
      final request = await client.openUrl('PUT', uri);
      request.headers.set('Content-Type', 'application/json; charset=utf-8');
      request.headers.set('Filename', 'pos_snapshot.json');
      request.headers.set('Title', 'Auntie Linda POS Cloud Sync');

      final envelope = <String, dynamic>{
        'store_id': config.storeId,
        'updated_by': updatedBy ?? config.terminalId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'payload': snapshot.toJson(),
      };

      final encoded = utf8.encode(jsonEncode(envelope));
      request.contentLength = encoded.length;
      request.add(encoded);

      final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
      await response.drain<void>();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const SyncDispatchResult.success();
      }
      return SyncDispatchResult.failure(
        'Cloud Relay HTTP ${response.statusCode}',
      );
    } catch (e) {
      return SyncDispatchResult.failure(e.toString());
    } finally {
      client.close(force: true);
    }
  }

  Future<CloudSnapshotPullResult> _pullZeroSetupRelaySnapshot() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://ntfy.sh/$_relayChannelTopic/json?poll=1&since=24h',
      );
      final request = await client.openUrl('GET', uri);
      request.headers.set('Accept', 'application/x-ndjson, application/json');

      final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
      final rawBody = await response.transform(utf8.decoder).join();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (rawBody.trim().isEmpty) {
          return const CloudSnapshotPullResult(isSuccess: true);
        }

        // ntfy returns NDJSON lines in chronological order; inspect from newest to oldest
        final lines = rawBody
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();

        for (var i = lines.length - 1; i >= 0; i--) {
          try {
            final eventObj = jsonDecode(lines[i]);
            if (eventObj is Map<String, dynamic>) {
              // 1. Check if ntfy stored the payload as an attachment URL (>4KB JSON)
              final attachment = eventObj['attachment'];
              if (attachment is Map<String, dynamic>) {
                final attachUrl = attachment['url'] as String?;
                if (attachUrl != null && attachUrl.startsWith('http')) {
                  final attachReq = await client.openUrl(
                    'GET',
                    Uri.parse(attachUrl),
                  );
                  final attachRes = await attachReq.close().timeout(
                        const Duration(seconds: 10),
                      );
                  if (attachRes.statusCode >= 200 &&
                      attachRes.statusCode < 300) {
                    final attachBody =
                        await attachRes.transform(utf8.decoder).join();
                    final inner = jsonDecode(attachBody);
                    if (inner is Map<String, dynamic> &&
                        inner['payload'] is Map<String, dynamic>) {
                      final snap = PosLocalSnapshot.fromJson(
                        inner['payload'] as Map<String, dynamic>,
                      );
                      final updatedAt = DateTime.tryParse(
                        inner['updated_at'] as String? ?? '',
                      );
                      final updatedBy = inner['updated_by'] as String?;
                      return CloudSnapshotPullResult(
                        isSuccess: true,
                        snapshot: snap,
                        updatedAt: updatedAt,
                        updatedBy: updatedBy,
                      );
                    }
                  }
                }
              }

              // 2. Or inline in `message` (<4KB JSON)
              final msgStr = eventObj['message'] as String?;
              if (msgStr != null && msgStr.trim().startsWith('{')) {
                final inner = jsonDecode(msgStr);
                if (inner is Map<String, dynamic> &&
                    inner['payload'] is Map<String, dynamic>) {
                  final snap = PosLocalSnapshot.fromJson(
                    inner['payload'] as Map<String, dynamic>,
                  );
                  final updatedAt = DateTime.tryParse(
                    inner['updated_at'] as String? ?? '',
                  );
                  final updatedBy = inner['updated_by'] as String?;
                  return CloudSnapshotPullResult(
                    isSuccess: true,
                    snapshot: snap,
                    updatedAt: updatedAt,
                    updatedBy: updatedBy,
                  );
                }
              }
            }
          } catch (_) {
            // Skip malformed or truncated message lines
          }
        }
        return const CloudSnapshotPullResult(isSuccess: true);
      }

      return CloudSnapshotPullResult(
        isSuccess: false,
        errorMessage: 'Cloud Relay HTTP ${response.statusCode}',
      );
    } catch (e) {
      return CloudSnapshotPullResult(
        isSuccess: false,
        errorMessage: e.toString(),
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Dispatches an outbox mutation to the configured Supabase PostgreSQL backend.
  Future<SyncDispatchResult> dispatchOutboxItem(
    SyncOutboxItem item, {
    String? accessToken,
  }) async {
    final transport = _customTransport;
    if (transport != null) {
      return transport(item);
    }

    if (!config.isCloudConfigured) {
      return const SyncDispatchResult.failure(
        'Offline / Local Mode: SUPABASE_URL not configured.',
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final Uri uri;
      final String method;
      final Object bodyData;

      if (item.operation.isRpc) {
        uri = Uri.parse(
          '${config.restBaseUrl}/rpc/${item.operation.endpointTarget}',
        );
        method = 'POST';
        bodyData = {'payload': item.payload};
      } else if (item.operation == SyncOperationType.deleteProduct ||
          item.operation == SyncOperationType.deleteCustomOrder ||
          item.operation == SyncOperationType.deleteStaffAccount) {
        uri = Uri.parse(
          '${config.restBaseUrl}/${item.operation.endpointTarget}?id=eq.${Uri.encodeComponent(item.entityId)}',
        );
        method = 'DELETE';
        bodyData = const <String, dynamic>{};
      } else {
        uri = Uri.parse(
          '${config.restBaseUrl}/${item.operation.endpointTarget}',
        );
        method = 'POST';
        bodyData = item.payload;
      }

      final request = await client.openUrl(method, uri);
      final token = (accessToken != null && accessToken.trim().isNotEmpty)
          ? accessToken.trim()
          : config.supabaseAnonKey.trim();

      request.headers.set('apikey', config.supabaseAnonKey.trim());
      request.headers.set('Authorization', 'Bearer $token');
      request.headers.set('Content-Type', 'application/json; charset=utf-8');
      request.headers.set('X-Idempotency-Key', item.idempotencyKey);
      request.headers.set('X-POS-Terminal-Id', config.terminalId);

      if (!item.operation.isRpc && method == 'POST') {
        request.headers.set(
          'Prefer',
          'resolution=merge-duplicates,return=representation',
        );
      }

      if (method != 'DELETE') {
        final encoded = utf8.encode(jsonEncode(bodyData));
        request.contentLength = encoded.length;
        request.add(encoded);
      }

      final response = await request.close().timeout(
            const Duration(seconds: 12),
          );
      final responseBody = await response.transform(utf8.decoder).join();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        Map<String, dynamic>? parsed;
        if (responseBody.trim().isNotEmpty) {
          final decoded = jsonDecode(responseBody);
          if (decoded is Map<String, dynamic>) {
            parsed = decoded;
          }
        }
        return SyncDispatchResult.success(responsePayload: parsed);
      }

      return SyncDispatchResult.failure(
        'HTTP ${response.statusCode}: ${responseBody.isEmpty ? "Request failed" : responseBody}',
      );
    } catch (e) {
      return SyncDispatchResult.failure(e.toString());
    } finally {
      client.close(force: true);
    }
  }
}
