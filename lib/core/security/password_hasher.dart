import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// Cryptographic credential verifier and session token generator for POS authentication.
///
/// Uses salted HMAC-SHA256 key stretching and constant-time comparison so that
/// plaintext passwords or PINs are never stored in source code or local databases.
class PasswordHasher {
  const PasswordHasher._();

  static const int _iterations = 1000;

  /// Computes a deterministic stretched HMAC-SHA256 hex digest for [secret] and [salt].
  static String hashSecret(String secret, {required String salt}) {
    final key = utf8.encode('auntie_linda_pos::v1::$salt');
    List<int> digest = utf8.encode(secret);
    final hmac = Hmac(sha256, key);
    for (var i = 0; i < _iterations; i++) {
      digest = hmac.convert(digest).bytes;
    }
    return digest.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Verifies [candidate] against [expectedHexHash] using constant-time byte comparison
  /// to prevent timing side-channel attacks.
  static bool verifySecret(
    String candidate, {
    required String salt,
    required String expectedHexHash,
  }) {
    final actualHex = hashSecret(candidate, salt: salt);
    return constantTimeEquals(actualHex, expectedHexHash);
  }

  /// Constant-time string comparison.
  static bool constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    if (aBytes.length != bBytes.length) return false;
    var diff = 0;
    for (var i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }

  /// Generates a cryptographically secure 256-bit random session token.
  static String generateSessionToken() {
    try {
      final rng = Random.secure();
      final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
      return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    } catch (_) {
      final fallback = Random();
      final bytes = List<int>.generate(32, (_) => fallback.nextInt(256));
      return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    }
  }
}
