import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'backend_config.dart';
import 'sync_outbox_item.dart';

/// Durable local storage engine for Auntie Linda's POS System.
///
/// Persists the complete POS catalog, FIFO batches, transactions, audit logs,
/// custom orders, and the durable offline `SyncOutboxItem` queue to
/// `<app_documents>/pos_local_db/pos_state_v1.json` using atomic temp-file
/// replacement so power loss or app restarts never corrupt local data.
///
/// Automatically falls back to in-memory storage when running inside headless
/// widget tests where platform channels are unavailable.
class LocalPosStore {
  LocalPosStore({Directory? customDirectory})
      : _customDirectory = customDirectory;

  final Directory? _customDirectory;
  PosLocalSnapshot? _memoryCache;
  BackendConfig? _configCache;

  static const String _subDirName = 'pos_local_db';
  static const String _fileName = 'pos_state_v1.json';
  static const String _configFileName = 'cloud_config_v1.json';

  PosLocalSnapshot? get memoryCache => _memoryCache;
  BackendConfig? get configCache => _configCache;

  Future<Directory?> _resolveStoreDirectory() async {
    if (_customDirectory != null) {
      if (!await _customDirectory.exists()) {
        await _customDirectory.create(recursive: true);
      }
      return _customDirectory;
    }
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final dir = Directory(
        '${docsDir.path}${Platform.pathSeparator}$_subDirName',
      );
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      // Headless test environment without path_provider channel
      return null;
    }
  }

  /// Loads the latest persisted POS snapshot from disk (or memory fallback).
  Future<PosLocalSnapshot?> loadSnapshot() async {
    final dir = await _resolveStoreDirectory();
    if (dir == null) return _memoryCache;

    try {
      final file = File('${dir.path}${Platform.pathSeparator}$_fileName');
      if (!await file.exists()) return _memoryCache;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return _memoryCache;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return _memoryCache;
      final snapshot = PosLocalSnapshot.fromJson(decoded);
      _memoryCache = snapshot;
      return snapshot;
    } catch (_) {
      return _memoryCache;
    }
  }

  /// Atomically writes the POS snapshot and outbox queue to disk.
  Future<bool> saveSnapshot(PosLocalSnapshot snapshot) async {
    _memoryCache = snapshot;
    final dir = await _resolveStoreDirectory();
    if (dir == null) return true;

    try {
      final targetPath = '${dir.path}${Platform.pathSeparator}$_fileName';
      final tempFile = File('$targetPath.tmp');
      final encoded = const JsonEncoder.withIndent('  ').convert(
        snapshot.toJson(),
      );
      await tempFile.writeAsString(encoded, flush: true);
      await tempFile.rename(targetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Loads persisted runtime Cloud Sync settings (`BackendConfig`) from disk.
  Future<BackendConfig?> loadCloudConfig() async {
    final dir = await _resolveStoreDirectory();
    if (dir == null) return _configCache;

    try {
      final file = File('${dir.path}${Platform.pathSeparator}$_configFileName');
      if (!await file.exists()) return _configCache;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return _configCache;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return _configCache;
      final cfg = BackendConfig.fromJson(decoded);
      _configCache = cfg;
      return cfg;
    } catch (_) {
      return _configCache;
    }
  }

  /// Atomically writes runtime Cloud Sync settings (`BackendConfig`) to disk.
  Future<bool> saveCloudConfig(BackendConfig config) async {
    _configCache = config;
    final dir = await _resolveStoreDirectory();
    if (dir == null) return true;

    try {
      final targetPath = '${dir.path}${Platform.pathSeparator}$_configFileName';
      final tempFile = File('$targetPath.tmp');
      final encoded = const JsonEncoder.withIndent('  ').convert(
        config.toJson(),
      );
      await tempFile.writeAsString(encoded, flush: true);
      await tempFile.rename(targetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Clears persisted state (used for testing or full terminal reset).
  Future<void> clear() async {
    _memoryCache = null;
    _configCache = null;
    final dir = await _resolveStoreDirectory();
    if (dir == null) return;
    try {
      final file = File('${dir.path}${Platform.pathSeparator}$_fileName');
      if (await file.exists()) {
        await file.delete();
      }
      final cfgFile = File(
        '${dir.path}${Platform.pathSeparator}$_configFileName',
      );
      if (await cfgFile.exists()) {
        await cfgFile.delete();
      }
    } catch (_) {}
  }
}
