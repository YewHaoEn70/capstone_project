/// Expense categories for a university student. Accommodation, groceries,
/// food, transport, utilities, phone, tuition, study supplies and health are
/// needs; entertainment and shopping are wants.
const expenseAccounts = [
  'Accommodation Expense',
  'Groceries Expense',
  'Food & Drinks Expense',
  'Transport Expense',
  'Utilities Expense',
  'Phone & Internet Expense',
  'Tuition & Fees Expense',
  'Study Supplies Expense',
  'Health Expense',
  'Entertainment Expense',
  'Shopping & Personal Expense',
  'Loan Instalment Expense',
  'Other Expense',
];

/// Categories counted as "wants" in the needs / wants split.
/// Every other expense category counts as a need (Other Expense is neither).
const wantAccounts = {'Entertainment Expense', 'Shopping & Personal Expense'};

/// Where money comes from. "PTPTN Loan Received" is a loan, not earnings, but
/// it is still money in the bank, so it is listed here and named clearly.
const incomeAccounts = [
  'Allowance Income',
  'Part-time & Internship Income',
  'Scholarship Income',
  'Freelance Income',
  'PTPTN Loan Received',
  'Other Income',
];

/// Accounts treated as cash for the cash flow report.
const cashAccounts = {'Cash', 'Bank'};

/// Account type, mirroring the `type` column of the accounts table in the
/// database: asset, liability, equity, income or expense. Anything unknown is
/// "other", so a mistyped account still shows up instead of disappearing.
String accountType(String account) {
  if (expenseAccounts.contains(account)) return 'expense';
  if (account == 'PTPTN Loan Received') return 'liability'; // a loan, not earnings
  if (incomeAccounts.contains(account)) return 'income';
  switch (account) {
    case 'Cash':
    case 'Bank':
    case 'SST Input Tax':
      return 'asset';
    case 'Accounts Payable':
      return 'liability';
    case "Owner's Capital":
      return 'equity';
  }
  return 'other';
}