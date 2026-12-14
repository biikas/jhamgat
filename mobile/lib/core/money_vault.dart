import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// On-phone storage for My Money: the last overview (shown offline, labelled with when it was fetched)
/// and one unfinished entry. Encrypted by Android Keystore, tied to the signed-in person, and wiped on
/// sign-out or account switch, so the next person never sees someone else's balances or drafts.
class MoneyVault {
  static const _storage = FlutterSecureStorage();
  static const _overviewKey = 'money.overview';
  static const _draftKey = 'money.draft';
  static const _notesKey = 'money.offlineNotes';

  static Future<void> saveOverview(int ownerId, Map overview) async {
    try {
      await _storage.write(
          key: _overviewKey,
          value: jsonEncode({'owner': ownerId, 'fetchedAt': DateTime.now().toIso8601String(), 'data': overview}));
    } catch (_) {}
  }

  /// (overview, fetchedAt) for this person, or null.
  static Future<(Map<String, dynamic>, DateTime)?> cachedOverview(int ownerId) async {
    try {
      final raw = await _storage.read(key: _overviewKey);
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (m['owner'] != ownerId) return null;
      return (Map<String, dynamic>.from(m['data'] as Map), DateTime.parse(m['fetchedAt'] as String));
    } catch (_) {
      return null;
    }
  }

  /// The unfinished "add money" entry. Its request id travels with it so a retry is never a second record.
  static Future<void> saveDraft(int ownerId, Map<String, dynamic> draft) async {
    try {
      await _storage.write(key: _draftKey, value: jsonEncode({'owner': ownerId, ...draft}));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> draft(int ownerId) async {
    try {
      final raw = await _storage.read(key: _draftKey);
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m['owner'] == ownerId ? m : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearDraft() async {
    try {
      await _storage.delete(key: _draftKey);
    } catch (_) {}
  }

  /// Money noted while offline (Offline screen): amount text in rupees, kind EXPENSE/INCOME, what for, when.
  /// Each becomes a pre-filled My Money entry once the phone is back online.
  static Future<List<Map<String, dynamic>>> offlineNotes(int ownerId) async {
    try {
      final raw = await _storage.read(key: _notesKey);
      if (raw == null) return [];
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (m['owner'] != ownerId) return [];
      return [for (final n in (m['notes'] as List)) Map<String, dynamic>.from(n as Map)];
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveOfflineNotes(int ownerId, List<Map<String, dynamic>> notes) async {
    try {
      await _storage.write(key: _notesKey, value: jsonEncode({'owner': ownerId, 'notes': notes}));
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      await _storage.delete(key: _notesKey);
      await _storage.delete(key: _overviewKey);
      await _storage.delete(key: _draftKey);
    } catch (_) {}
  }
}
