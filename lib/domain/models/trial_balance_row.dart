class TrialBalanceRow {
  final String account;
  final int debitEntries;
  final int creditEntries;
  const TrialBalanceRow(this.account, this.debitEntries, this.creditEntries);

  int get net => debitEntries - creditEntries;
  int get debit => net > 0 ? net : 0;
  int get credit => net < 0 ? -net : 0;
}
