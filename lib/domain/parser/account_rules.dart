import '../../core/constants.dart';

/// Words that hint at an expense category. Add words here to teach the app.
/// Whole words only; a trailing "s" is allowed ("noodle" matches "noodles").
/// Keys must be names from `expenseAccounts`. On a tie, the earlier one wins.
const accountKeywords = <String, List<String>>{
  'Accommodation Expense': [
    'rent', 'sewa', 'hostel', 'dormitory', 'dorm', 'accommodation', 'tenancy', 'deposit',
  ],
  'Groceries Expense': [
    'speedmart', 'mart', 'giant', 'lotus', 'aeon', 'mydin', 'econsave', 'tesco',
    'jaya grocer', 'village grocer', 'grocery', 'groceries', 'supermarket',
    'hypermarket', 'minimart', 'sundry',
  ],
  'Food & Drinks Expense': [
    'cafe', 'restaurant', 'restoran', 'kopitiam', 'bistro', 'bar', 'coffee', 'kopi',
    'tea', 'teh', 'noodle', 'mee', 'rice', 'nasi', 'soup', 'burger', 'pizza',
    'chicken', 'ayam', 'bakery', 'food', 'kitchen', 'mamak', 'steak', 'sushi',
    'juice', 'latte', 'mcdonald', 'kfc', 'starbucks', 'zus', 'tealive',
    'secret recipe', 'old town', 'dominos', 'subway', 'grabfood', 'foodpanda',
  ],
  'Transport Expense': [
    'grab', 'taxi', 'petrol', 'petronas', 'petron', 'shell', 'caltex', 'bhp',
    'parking', 'toll', 'mrt', 'lrt', 'ktm', 'bus', 'rapidkl', 'flight', 'airasia',
  ],
  'Utilities Expense': [
    'electricity', 'electric', 'water', 'tenaga', 'tnb', 'syabas', 'air selangor',
    'indah water', 'sewerage',
  ],
  'Phone & Internet Expense': [
    'digi', 'celcom', 'celcomdigi', 'maxis', 'hotlink', 'unifi', 'u mobile',
    'umobile', 'prepaid', 'broadband', 'internet',
  ],
  'Tuition & Fees Expense': [
    'tuition', 'yuran', 'exam', 'registration', 'university', 'universiti',
  ],
  'Study Supplies Expense': [
    'stationery', 'paper', 'pen', 'stapler', 'ink', 'toner', 'bookstore', 'popular',
    'mph', 'kinokuniya', 'book', 'printing', 'photocopy', 'notebook', 'folder',
    'marker', 'calculator',
  ],
  'Health Expense': [
    'clinic', 'klinik', 'pharmacy', 'farmasi', 'guardian', 'watsons', 'caring',
    'hospital', 'medicine', 'ubat', 'dental', 'dentist', 'doctor',
  ],
  'Entertainment Expense': [
    'cinema', 'tgv', 'gsc', 'movie', 'netflix', 'spotify', 'disney', 'steam', 'game',
    'gaming', 'gym', 'fitness', 'karaoke', 'concert', 'ticket', 'bowling',
  ],
  'Shopping & Personal Expense': [
    'lazada', 'zalora', 'uniqlo', 'mr diy', 'daiso', 'miniso', 'clothes', 'shirt',
    'shoes', 'salon', 'barber', 'haircut', 'cosmetic',
  ],
  'Loan Instalment Expense': [
    'instalment', 'installment', 'ansuran', 'loan', 'hire purchase',
  ],
};

final _patterns = <String, RegExp>{
  for (final e in accountKeywords.entries)
    e.key: RegExp(
      '\\b(${e.value.map(RegExp.escape).join('|')})s?\\b',
      caseSensitive: false,
    ),
};

/// Best expense account for [text] (a vendor or item name), or null if unsure.
String? guessAccount(String text) {
  String? best;
  var bestCount = 0;
  for (final e in _patterns.entries) {
    if (!expenseAccounts.contains(e.key)) continue; // must exist in the dropdown
    final n = e.value.allMatches(text).length;
    if (n > bestCount) {
      best = e.key;
      bestCount = n;
    }
  }
  return best;
}