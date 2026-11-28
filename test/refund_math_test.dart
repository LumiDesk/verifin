import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/ledger_math.dart';
import 'package:verifin/app/models.dart';

void main() {
  LedgerEntry expense({
    String id = 'e1',
    int amount = 25089,
    String currencyCode = 'CNY',
  }) {
    return LedgerEntry(
      id: id,
      bookId: 'default',
      type: EntryType.expense,
      amount: amount,
      currencyCode: currencyCode,
      categoryId: 'dining',
      accountId: '',
      note: '',
      occurredAt: DateTime(2026, 9, 12),
    );
  }

  LedgerEntry refund(
    String id,
    int amount, {
    String expenseId = 'e1',
    String currencyCode = 'CNY',
    bool settled = true,
  }) {
    return LedgerEntry(
      id: id,
      bookId: 'default',
      type: EntryType.refund,
      amount: amount,
      currencyCode: currencyCode,
      categoryId: 'dining',
      accountId: '',
      note: '',
      occurredAt: DateTime(2026, 9, 12),
      refundOf: expenseId,
      settledAt: settled ? DateTime(2026, 9, 12) : null,
    );
  }

  test('剩余可退金额按原币 minor unit 归一化', () {
    final remaining = remainingRefundableAmount(expense(), <LedgerEntry>[
      refund('r1', 5000),
      refund('r2', 5000),
      refund('r3', 5100),
      refund('r4', 5100),
    ]);

    expect(remaining, 4889);
  });

  test('待到账退款也占用可退额度', () {
    final remaining = remainingRefundableAmount(
      expense(amount: 20000),
      <LedgerEntry>[refund('r1', 6000), refund('r2', 4000, settled: false)],
    );

    expect(remaining, 10000);
  });

  test('编辑已有退款时排除自身', () {
    final remaining = remainingRefundableAmount(
      expense(amount: 10000),
      <LedgerEntry>[refund('r1', 3000), refund('r2', 4000)],
      excludeRefundId: 'r1',
    );

    expect(remaining, 6000);
  });

  test('超额退款钳到零，非支出返回零', () {
    expect(
      remainingRefundableAmount(expense(amount: 10000), <LedgerEntry>[
        refund('r1', 6000),
        refund('r2', 7000),
      ]),
      0,
    );

    final income = expense(amount: 10000);
    expect(
      remainingRefundableAmount(
        LedgerEntry(
          id: income.id,
          bookId: income.bookId,
          type: EntryType.income,
          amount: income.amount,
          categoryId: income.categoryId,
          accountId: income.accountId,
          note: income.note,
          occurredAt: income.occurredAt,
        ),
        <LedgerEntry>[refund('r1', 10)],
      ),
      0,
    );
  });

  test('零位与三位小数币种按各自 minor unit 归一化', () {
    expect(
      remainingRefundableAmount(
        expense(amount: 1000, currencyCode: 'JPY'),
        <LedgerEntry>[refund('r1', 333, currencyCode: 'JPY')],
      ),
      667,
    );
    expect(
      remainingRefundableAmount(
        expense(amount: 1005, currencyCode: 'KWD'),
        <LedgerEntry>[refund('r1', 1, currencyCode: 'KWD')],
      ),
      1004,
    );
  });
}
