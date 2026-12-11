import 'dart:math' show max;
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../models/parsed_document.dart';
import 'account_rules.dart';
import 'bill_keywords.dart';

class _Amt {
  final int sen; // signed
  final int start;
  final int end;
  _Amt(this.sen, this.start, this.end);
}

class _Dt {
  final DateTime date;
  final int start;
  _Dt(this.date, this.start);
}

/// Raw OCR text -> ParsedDocument. Tolerates 1-2 decimals, "RM", negative
/// amounts and OCR noise like "1.193.4", "127,4", "208..0".
class ReceiptParser {
  static final _amtRe = RegExp(
      r'(-)?\s*(?:RM)?\s*(\d{1,3}(?:[.,]\d{3})*|\d+)[.,]{1,2}(\d{1,2})(?!\d)(?!\s*%)',
      caseSensitive: false);
  static final _addOnRe = RegExp(r'\(?\s*\+\s*RM\s*[\d.,]+\s*\)?', caseSensitive: false);
  static final _dmy = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4}|\d{2})\b');
  static final _ymd = RegExp(r'\b(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})\b');
  static final _dMonY = RegExp(
      r'\b(\d{1,2})\s+(jan|feb|mar|mac|apr|may|mei|jun|jul|aug|ogo|sep|oct|okt|nov|dec|dis)[a-z]*\.?,?\s+(\d{4})\b',
      caseSensitive: false);
  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'mac': 3, 'apr': 4, 'may': 5, 'mei': 5,
    'jun': 6, 'jul': 7, 'aug': 8, 'ogo': 8, 'sep': 9, 'oct': 10, 'okt': 10,
    'nov': 11, 'dec': 12, 'dis': 12,
  };
  static final _skipItem = RegExp(
      r'\b(cash|change|rounding|tender|visa|master|card|balance|paid|payment|invoice|receipt|tel|ref|date|time|cashier|table|order|served|patron)\b');
  static final _skipVendor = RegExp(
      r'\b(invoice|receipt|tax|tel|phone|fax|www|http|date|order|served|time|patron|table|no)\b',
      caseSensitive: false);

  ParsedDocument parse(String raw) {
    final lines = raw
        .split('\n')
        .map((l) => l.trim().replaceAll(_addOnRe, '').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final candidates = _candidates(lines);
    if (lines.any((l) => currentChargesWords.any((w) => _find(l, w) >= 0))) {
      final bill = _parseBill(lines, candidates);
      if (bill != null) return bill;
    }

    final totalCands = <int>[];
    final allPos = <int>[];
    final items = <ParsedItem>[];
    var tax = 0, service = 0, discount = 0;

    for (final l in lines) {
      if (_isDate(l)) continue;
      final amts = _amounts(l);
      if (amts.isEmpty) continue;
      final low = l.toLowerCase();
      final last = amts.last.sen;
      allPos.addAll(amts.map((a) => a.sen).where((s) => s > 0));

      if (low.contains('subtotal') || low.contains('sub total')) continue;
      if (low.contains('discount')) {
        discount = max(discount, last.abs());
        continue;
      }
      if (RegExp(r'service\s*charge').hasMatch(low)) {
        service = max(service, last.abs());
        continue;
      }
      if (RegExp(r'\b(sst|gst|tax)\b').hasMatch(low) &&
          !low.contains('invoice') &&
          !RegExp(r'\btotal\b').hasMatch(low)) {
        tax = max(tax, last.abs());
        continue;
      }
      final isTotal = RegExp(r'\b(total|grand|amount due|amount payable|jumlah)\b').hasMatch(low) ||
          RegExp(r'^amount\b').hasMatch(low);
      if (isTotal && !RegExp(r'qty|item|saving|tender|change').hasMatch(low)) {
        totalCands.add(last);
        continue;
      }
      if (_skipItem.hasMatch(low)) continue;

      var name = l
          .substring(0, amts.first.start)
          .replaceFirst(RegExp(r'^\d+\s*[xX@]?\s+'), '')
          .replaceFirst(RegExp(r'RM\s*$', caseSensitive: false), '')
          .trim();
      if (!RegExp(r'[A-Za-z]{2}').hasMatch(name) || last <= 0) continue;
      items.add(ParsedItem(name: name, amount: last));
    }

    int? total = totalCands.isEmpty ? null : totalCands.reduce(max);
    if (total == null) {
      // Column-style OCR: the paid amount repeats the total.
      final counts = <int, int>{};
      for (final s in allPos) {
        counts[s] = (counts[s] ?? 0) + 1;
      }
      final dups = counts.entries.where((e) => e.value > 1).map((e) => e.key);
      if (dups.isNotEmpty) total = dups.reduce(max);
    }

    if (service > 0) items.add(ParsedItem(name: 'Service charge', amount: service));
    if (discount > 0) items.add(ParsedItem(name: 'Discount', amount: -discount));

    if (total != null) {
      final base = items.fold<int>(0, (s, i) => s + i.amount);
      final diff = total - tax - base;
      if (items.isEmpty) {
        items.add(ParsedItem(name: 'Receipt total', amount: total - tax));
      } else if (diff != 0) {
        // A gap equal to 6% or 8% of the items is most likely a tax line the
        // OCR missed, so it goes in the tax field and not in the item list.
        final looksLikeTax =
            tax == 0 && diff > 0 && [6, 8].any((r) => (base * r / 100 - diff).abs() <= 1);
        if (looksLikeTax) {
          tax = diff;
        } else {
          items.add(ParsedItem(name: diff > 0 ? 'Other / rounding' : 'Adjustment', amount: diff));
        }
      }
    }

    // Default accounts: the vendor decides the main one (a cafe -> Meals), an
    // item's own name can override it, and extra lines (service charge,
    // discount, rounding) follow the main account.
    final vendor = _vendor(lines);
    final counts = <String, int>{};
    for (final i in items) {
      final g = guessAccount(i.name);
      if (g != null) counts[g] = (counts[g] ?? 0) + 1;
    }
    final byItems = counts.isEmpty
        ? null
        : (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    final main = guessAccount(vendor) ?? byItems ?? 'Other Expense';
    for (final i in items) {
      i.account = guessAccount(i.name) ?? main;
    }

    return ParsedDocument(
      vendor: vendor,
      date: _date(lines) ?? DateTime.now(),
      items: items,
      tax: tax,
      account: main,
      needsReview: total == null,
      candidates: candidates,
    );
  }

  // ---------------------------------------------------------------- bills

  /// Utility / phone bills. Record the CURRENT charges. The total payable can
  /// be 0 or negative when the customer has credit, so it is never the cost.
  /// Detail labels are copied from the scanned text, not translated.
  ParsedDocument? _parseBill(List<String> lines, List<AmountCandidate> candidates) {
    int? charges, payable, previous, payment, adjustment, rounding, discount, tax;
    String? period;
    DateTime? billDate, dueDate;
    final labels = <String, String>{}; // id -> label as printed on the bill

    int? take(String id, String line, List<_Amt> a, List<String> words, {bool useLast = false}) {
      final key = _firstWord(line, words);
      if (key == null) return null;
      final v = useLast ? (a.isEmpty ? null : a.last.sen) : _after(line, a, key);
      if (v != null) labels.putIfAbsent(id, () => _label(line, a, key));
      return v;
    }

    for (final l in lines) {
      final a = _amounts(l);
      final ds = _allDates(l);

      final c = take('charges', l, a, currentChargesWords);
      if (c != null && c > 0) charges = max(charges ?? 0, c);
      payable ??= take('payable', l, a, totalPayableWords);
      previous ??= take('previous', l, a, previousBalanceWords);
      payment ??= take('payment', l, a, paymentWords);
      adjustment ??= take('adjustment', l, a, adjustmentWords);
      rounding ??= take('rounding', l, a, roundingWords);
      discount ??= take('discount', l, a, discountWords, useLast: true);
      final t = take('tax', l, a, taxWords);
      if (t != null && t > 0) tax ??= t;

      if (ds.isNotEmpty) {
        if (billDate == null && _firstWord(l, billDateWords) != null) billDate = ds.first.date;
        final dw = _firstWord(l, dueDateWords);
        if (dueDate == null && dw != null) {
          dueDate = ds.first.date;
          labels['due'] = _slice(l, dw);
        }
      }
      if (period == null && ds.length >= 2) {
        final pw = _firstWord(l, periodWords);
        if (pw != null) {
          period = '${formatDate(ds[0].date)} - ${formatDate(ds[1].date)}';
          labels['period'] = _slice(l, pw);
        }
      }
    }
    if (charges == null) return null;

    // The service tax is already inside the current charges. Split it out so
    // the item is the pre-tax amount and the tax sits in the SST field.
    var itemAmount = charges;
    var taxAmount = 0;
    if (tax != null && tax > 0 && tax * 100 <= charges * 20) {
      itemAmount = charges - tax;
      taxAmount = tax;
    }

    // No "due date" label: a later date within 60 days of the bill date is
    // probably the due date, so show it as an estimate.
    if (dueDate == null && billDate != null) {
      DateTime? best;
      for (final l in lines) {
        for (final d in _allDates(l)) {
          final gap = d.date.difference(billDate).inDays;
          if (gap > 0 && gap <= 60 && (best == null || d.date.isAfter(best))) best = d.date;
        }
      }
      if (best != null) {
        dueDate = best;
        labels['due'] = 'Due date (estimated)';
      }
    }

    String lab(String id, String fallback) => labels[id] ?? fallback;
    final details = <String, String>{};
    if (period != null) details[lab('period', 'Billing period')] = period;
    if (previous != null) details[lab('previous', 'Previous balance')] = formatRM(previous);
    if (payment != null) details[lab('payment', 'Payments')] = formatRM(payment);
    if (adjustment != null) details[lab('adjustment', 'Adjustments')] = formatRM(adjustment);
    if (rounding != null) details[lab('rounding', 'Rounding')] = formatRM(rounding);
    if (discount != null) details[lab('discount', 'Discounts')] = formatRM(discount);
    if (tax != null) details[lab('tax', 'Service tax')] = formatRM(tax);
    details[lab('charges', 'Current charges')] = formatRM(charges);
    if (payable != null) details[lab('payable', 'Total payable')] = formatRM(payable);
    if (dueDate != null) details[lab('due', 'Due date')] = formatDate(dueDate);

    final text = lines.join('\n');
    KnownBiller? biller;
    for (final b in knownBillers) {
      if (RegExp(b.pattern, caseSensitive: false).hasMatch(text)) {
        biller = b;
        break;
      }
    }

    return ParsedDocument(
      vendor: biller?.name ?? _vendor(lines),
      date: billDate ?? _date(lines) ?? DateTime.now(),
      items: [
        ParsedItem(
          name: biller?.item ?? 'Bill',
          amount: itemAmount,
          account: biller?.account ?? 'Other Expense',
        ),
      ],
      tax: taxAmount,
      account: biller?.account ?? 'Other Expense',
      isBill: payable == null || payable > 0, // zero or credit = nothing owed
      amountDue: payable,
      details: details,
      candidates: candidates,
    );
  }

  String? _firstWord(String line, List<String> words) {
    for (final w in words) {
      if (_find(line, w) >= 0) return w;
    }
    return null;
  }

  /// Index of [key] in [line] (case-insensitive). Keys of 10+ characters
  /// also match with one OCR typo, e.g. "Current Bll Amount".
  int _find(String line, String key) {
    final low = line.toLowerCase();
    final exact = low.indexOf(key);
    if (exact >= 0 || key.length < 10) return exact;
    for (final len in [key.length, key.length - 1, key.length + 1]) {
      for (var i = 0; i + len <= low.length; i++) {
        if (_withinOneEdit(low.substring(i, i + len), key)) return i;
      }
    }
    return -1;
  }

  bool _withinOneEdit(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0, j = 0, edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (a.length < b.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    return edits + (a.length - i) + (b.length - j) <= 1;
  }

  /// First amount appearing to the right of [key] in the line.
  int? _after(String line, List<_Amt> a, String key) {
    final i = _find(line, key);
    if (i < 0) return null;
    for (final x in a) {
      if (x.start >= i) return x.sen;
    }
    return null;
  }

  /// The label text as scanned: from [key] up to the next amount.
  String _label(String line, List<_Amt> a, String key) {
    final i = _find(line, key);
    if (i < 0) return key;
    var end = line.length;
    for (final x in a) {
      if (x.start >= i) {
        end = x.start;
        break;
      }
    }
    final s = line.substring(i, end).replaceAll(RegExp(r'[:\s]+$'), '').trim();
    return s.isEmpty ? key : s;
  }

  /// [key] with the capitalisation used on the bill.
  String _slice(String line, String key) {
    final i = _find(line, key);
    return i < 0 ? key : line.substring(i, i + key.length);
  }

  // -------------------------------------------------------------- helpers

  /// Every positive amount in the scan with the text before it, so the user
  /// can tap the right one when the parser is unsure.
  List<AmountCandidate> _candidates(List<String> lines) {
    final out = <AmountCandidate>[];
    final seen = <String>{};
    for (final l in lines) {
      if (_isDate(l)) continue;
      var prevEnd = 0;
      for (final x in _amounts(l)) {
        var label = l
            .substring(prevEnd, x.start)
            .replaceAll(RegExp(r'^[\s:]+|[\s:]+$'), '')
            .replaceFirst(RegExp(r'\s*RM$', caseSensitive: false), '')
            .trim();
        prevEnd = x.end;
        if (x.sen <= 0) continue;
        if (label.isEmpty) label = '(no label)';
        if (seen.add('$label|${x.sen}')) out.add(AmountCandidate(label, x.sen));
        if (out.length >= 40) return out;
      }
    }
    return out;
  }

  bool _isDate(String l) => _ymd.hasMatch(l) || _dmy.hasMatch(l);

  List<_Amt> _amounts(String line) => [
        for (final m in _amtRe.allMatches(line))
          _Amt(
            (m.group(1) != null ? -1 : 1) *
                (int.parse(m.group(2)!.replaceAll(RegExp(r'[.,]'), '')) * 100 +
                    int.parse(m.group(3)!.padRight(2, '0'))),
            m.start,
            m.end,
          ),
      ];

  static final _addressWords = RegExp(
      r'\b(jalan|jln|lorong|lrg|taman|lot|blok|block|level|tingkat|persiaran|lebuh|bandar|seksyen|section)\b|\b\d{5}\b',
      caseSensitive: false);
  static const _states = {
    'selangor', 'johor', 'kedah', 'kelantan', 'melaka', 'negeri sembilan', 'pahang',
    'perak', 'perlis', 'penang', 'pulau pinang', 'sabah', 'sarawak', 'terengganu',
    'kuala lumpur', 'putrajaya', 'labuan', 'malaysia',
  };

  String _vendor(List<String> lines) {
    for (final l in lines.take(8)) {
      // Rebuilt rows join separate pieces of text with 2+ spaces. Judge each
      // piece alone, so "Cadar Remnicko Sarikei  ORDER RECEIPT" still gives the
      // shop name, and address lines are never taken as the vendor.
      for (final seg in l.split(RegExp(r'\s{2,}'))) {
        final t = seg.trim();
        final plain = t.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), '').trim();
        if (RegExp(r'[A-Za-z]{3}').hasMatch(t) &&
            !t.contains(':') &&
            !_skipVendor.hasMatch(t) &&
            !_addressWords.hasMatch(t) &&
            !_states.contains(plain)) {
          return t;
        }
      }
    }
    return '';
  }

  /// All dates in a line, left to right: 2024-04-30, 23.09.2020, 01 Apr 2019.
  List<_Dt> _allDates(String l) {
    final out = <_Dt>[];
    for (final m in _ymd.allMatches(l)) {
      final d = _make(m.group(1)!, m.group(2)!, m.group(3)!);
      if (d != null) out.add(_Dt(d, m.start));
    }
    for (final m in _dmy.allMatches(l)) {
      final d = _make(m.group(3)!, m.group(2)!, m.group(1)!);
      if (d != null) out.add(_Dt(d, m.start));
    }
    for (final m in _dMonY.allMatches(l)) {
      final mon = _months[m.group(2)!.toLowerCase()];
      if (mon == null) continue;
      final d = _make(m.group(3)!, '$mon', m.group(1)!);
      if (d != null) out.add(_Dt(d, m.start));
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  DateTime? _date(List<String> lines) {
    for (final l in lines) {
      final ds = _allDates(l);
      if (ds.isNotEmpty) return ds.first.date;
    }
    return null;
  }

  DateTime? _make(String y, String m, String d) {
    var year = int.parse(y);
    if (year < 100) year += 2000;
    final month = int.parse(m), day = int.parse(d);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day);
    return dt.month == month ? dt : null;
  }
}