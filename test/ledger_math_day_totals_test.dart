import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/ledger_math.dart';
import 'package:verifin/app/models.dart';

LedgerEntry _entry({
  required String id,
  required EntryType type,
  required int amount,
  required DateTime occurredAt,
  int refundedAmount = 0,
}) {
  return LedgerEntry(
    id: id,
    bookId: 'default',
    type: type,
    amount: amount,
    categoryId: 'dining',
    accountId: 'cash',
    note: '',
    occurredAt: occurredAt,
    refundedAmount: refundedAmount,
  );
}

void main() {
  test('dayExpenseTotal sums only same-day expense net amounts', () {
    final today = DateTime(2026, 5, 10, 12);
    final entries = <LedgerEntry>[
      _entry(
        id: 'a',
        type: EntryType.expense,
        amount: 10000,
        occurredAt: DateTime(2026, 5, 10, 8),
      ),
      _entry(
        id: 'b',
        type: EntryType.expense,
        amount: 5000,
        occurredAt: DateTime(2026, 5, 10, 22),
        refundedAmount: 2000,
      ),
      _entry(
        id: 'income-today',
        type: EntryType.income,
        amount: 99900,
        occurredAt: DateTime(2026, 5, 10, 9),
      ),
      _entry(
        id: 'yesterday',
        type: EntryType.expense,
        amount: 99900,
        occurredAt: DateTime(2026, 5, 9, 23),
      ),
    ];
    // 100 + (50 - 20 refunded) = 130.
    expect(dayExpenseTotal(entries, today), 13000);
  });

  test('dayExpenseTotal returns 0 when nothing today', () {
    final entries = <LedgerEntry>[
      _entry(
        id: 'a',
        type: EntryType.expense,
        amount: 10000,
        occurredAt: DateTime(2026, 5, 9),
      ),
    ];
    expect(dayExpenseTotal(entries, DateTime(2026, 5, 10)), 0);
  });
}
