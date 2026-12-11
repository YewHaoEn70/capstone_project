/// Words that carry the same meaning on different bills (English / Malay).
/// To support a new bill, add its wording here: no parser logic changes.
/// Put more specific phrases first.

const currentChargesWords = [
  'caj semasa', 'bil semasa', 'current bill amount', 'total current charges', 'current charges',
];
const previousBalanceWords = [
  'previous overdue amount', 'baki terdahulu', 'previous balance', 'tunggakan',
];
const totalPayableWords = [
  'jumlah perlu dibayar', 'total outstanding amount', 'total amount payable',
  'total amount due', 'amount due',
];
const paymentWords = [
  'bayaran sehingga kini', 'payment received', 'bayaran diterima', 'bayaran akhir', 'payments',
];
const adjustmentWords = ['adjustments', 'adjustment', 'pelarasan'];
const roundingWords = ['penggenapan', 'rounding'];
const discountWords = ['diskaun rangsangan', 'discounts', 'discount', 'diskaun'];
const taxWords = ['service tax', 'sst'];

const billDateWords = ['tarikh bil', 'invoice date', 'statement date', 'bill date', 'tarikh penyata'];
const dueDateWords = ['tarikh akhir bayaran', 'bayar sebelum', 'due date', 'due by', 'payment due'];
const periodWords = ['tempoh bil', 'invoice period', 'billing period'];

class KnownBiller {
  final String pattern; // regex found anywhere on the bill
  final String name;
  final String account;
  final String item;
  const KnownBiller(this.pattern, this.name, this.account, this.item);
}

/// Seen on real samples: TNB and Digi. Maxis / Unifi: name detection only.
const knownBillers = [
  KnownBiller(r'\bair\s+selangor\b', 'Air Selangor', 'Utilities Expense', 'Bil Air'),
  KnownBiller(r'tenaga\s*nasional|\btnb\b', 'Tenaga Nasional Berhad', 'Utilities Expense', 'Bil Elektrik'),
  KnownBiller(r'\bdigi\b', 'Digi Telecommunications', 'Phone & Internet Expense', 'Invoice'),
  KnownBiller(r'\bmaxis\b|\bhotlink\b', 'Maxis', 'Phone & Internet Expense', 'Bill'),
  KnownBiller(r'\bunifi\b|telekom malaysia', 'TM Unifi', 'Phone & Internet Expense', 'Bill'),
];