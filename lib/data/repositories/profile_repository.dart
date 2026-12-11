import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The user's own settings (first-time setup, buffer), stored in the
/// `profiles` table. Row-level security returns only the logged-in user's row.
class ProfileRepository extends ChangeNotifier {
  ProfileRepository._();
  static final instance = ProfileRepository._();

  SupabaseClient get _db => Supabase.instance.client;

  bool _loaded = false;
  bool _skipped = false; // "Skip for now": asked again at the next login
  bool setupDone = false;
  int buffer = 0; // sen the user wants to keep aside
  int monthlyIncome = 0; // sen
  int? incomeDay;

  /// True when the first-time setup screen should be shown.
  bool get needsSetup => _loaded && !setupDone && !_skipped;

  Future<void> load() async {
    final row = await _db.from('profiles').select().maybeSingle();
    if (row != null) {
      setupDone = row['setup_done'] as bool? ?? false;
      buffer = (row['buffer'] as num?)?.toInt() ?? 0;
      monthlyIncome = (row['monthly_income'] as num?)?.toInt() ?? 0;
      incomeDay = (row['income_day'] as num?)?.toInt();
    }
    _loaded = true;
    notifyListeners();
  }

  /// Forget everything in memory (on logout).
  void clear() {
    _loaded = false;
    _skipped = false;
    setupDone = false;
    buffer = 0;
    monthlyIncome = 0;
    incomeDay = null;
  }

  void skipSetup() {
    _skipped = true;
    notifyListeners();
  }

  Future<void> saveSetup({
    required int buffer,
    required int monthlyIncome,
    int? incomeDay,
  }) async {
    await _db.from('profiles').upsert({
      'user_id': _db.auth.currentUser!.id,
      'buffer': buffer,
      'monthly_income': monthlyIncome,
      'income_day': incomeDay,
      'setup_done': true,
    });
    this.buffer = buffer;
    this.monthlyIncome = monthlyIncome;
    this.incomeDay = incomeDay;
    setupDone = true;
    notifyListeners();
  }

  /// Change just the buffer (the Plan tab).
  Future<void> saveBuffer(int value) async {
    await _db.from('profiles').upsert({
      'user_id': _db.auth.currentUser!.id,
      'buffer': value,
    });
    buffer = value;
    notifyListeners();
  }
}