import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// An expense being written. Lives only on this phone until published, and is never shown as
/// published. Its id doubles as the server idempotency key, so retrying never creates a second bill.
class ExpenseDraft {
  ExpenseDraft({required this.id, required this.groupId});

  final String id;
  int groupId;
  String groupName = '';
  int? outingId;
  String outingTitle = 'General expenses';
  String title = '';
  String category = 'FOOD';
  String merchant = '';
  String note = '';
  DateTime date = DateTime.now();
  String totalText = '';
  int? payerId;
  List<int> participants = [];
  bool participantsReviewed = false;
  String splitMode = 'EQUAL';
  Map<int, String> exact = {};
  int? receiptFileId;
  String? receiptLocalPath;
  bool confirmDuplicate = false;

  /// LOCAL_DRAFT, SENDING, FAILED, UNCERTAIN
  String sync = 'LOCAL_DRAFT';
  String? lastError;
  DateTime updatedAt = DateTime.now();

  static ExpenseDraft fresh(int groupId) => ExpenseDraft(id: const Uuid().v4(), groupId: groupId);

  bool get hasContent => title.isNotEmpty || totalText.isNotEmpty || receiptFileId != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'groupId': groupId,
        'groupName': groupName,
        'outingId': outingId,
        'outingTitle': outingTitle,
        'title': title,
        'category': category,
        'merchant': merchant,
        'note': note,
        'date': date.toIso8601String(),
        'totalText': totalText,
        'payerId': payerId,
        'participants': participants,
        'participantsReviewed': participantsReviewed,
        'splitMode': splitMode,
        'exact': exact.map((k, v) => MapEntry(k.toString(), v)),
        'receiptFileId': receiptFileId,
        'receiptLocalPath': receiptLocalPath,
        'confirmDuplicate': confirmDuplicate,
        'sync': sync,
        'lastError': lastError,
        'updatedAt': updatedAt.toIso8601String(),
      };

  static ExpenseDraft fromJson(Map<String, dynamic> j) {
    final d = ExpenseDraft(id: j['id'], groupId: j['groupId']);
    d.groupName = j['groupName'] ?? '';
    d.outingId = j['outingId'];
    d.outingTitle = j['outingTitle'] ?? 'General expenses';
    d.title = j['title'] ?? '';
    d.category = j['category'] ?? 'FOOD';
    d.merchant = j['merchant'] ?? '';
    d.note = j['note'] ?? '';
    d.date = DateTime.tryParse(j['date'] ?? '') ?? DateTime.now();
    d.totalText = j['totalText'] ?? '';
    d.payerId = j['payerId'];
    d.participants = List<int>.from(j['participants'] ?? []);
    d.participantsReviewed = j['participantsReviewed'] ?? false;
    d.splitMode = j['splitMode'] ?? 'EQUAL';
    d.exact = ((j['exact'] as Map?) ?? {}).map((k, v) => MapEntry(int.parse(k.toString()), v.toString()));
    d.receiptFileId = j['receiptFileId'];
    d.receiptLocalPath = j['receiptLocalPath'];
    d.confirmDuplicate = j['confirmDuplicate'] ?? false;
    d.sync = j['sync'] ?? 'LOCAL_DRAFT';
    d.lastError = j['lastError'];
    d.updatedAt = DateTime.tryParse(j['updatedAt'] ?? '') ?? DateTime.now();
    return d;
  }
}

class DraftStore {
  static const _key = 'expenseDrafts';

  static Future<List<ExpenseDraft>> all() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => ExpenseDraft.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<ExpenseDraft>> forGroup(int groupId) async => (await all()).where((d) => d.groupId == groupId).toList();

  static Future<ExpenseDraft?> byId(String id) async {
    for (final d in await all()) {
      if (d.id == id) return d;
    }
    return null;
  }

  static Future<void> save(ExpenseDraft d) async {
    d.updatedAt = DateTime.now();
    final list = (await all()).where((x) => x.id != d.id).toList()..add(d);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  static Future<void> remove(String id) async {
    final list = (await all()).where((x) => x.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }
}
