import '../../currency_math.dart';
import '../../models.dart';

/// 生成一条交易的可比较指纹，用于识别「同一份账单被重复导入」。
///
/// 只比较用户可见、且同一文件重复导入时稳定的字段：类型、发生时间、原币金额、
/// 币种、账户名、转入账户名、分类名、备注。导入计划里的账户/分类 id 每次解析
/// 都会重新生成，不能直接比 id，所以调用方传入 id → 名称映射。
///
/// 备注按 trim 后比较；金额按 minor unit 归一，避免 0.1+0.2 之类的尾差。
String importEntryFingerprint(
  LedgerEntry entry, {
  required Map<String, String> accountNames,
  required Map<String, String> categoryLabels,
}) {
  String accountName(String? id) {
    if (id == null || id.isEmpty) return '';
    return accountNames[id] ?? id;
  }

  final amount = normalizeCurrencyAmount(entry.amount, entry.currencyCode);
  return <String>[
    entry.type.storageValue,
    entry.occurredAt.toIso8601String(),
    amount.toString(),
    entry.currencyCode,
    accountName(entry.accountId),
    accountName(entry.toAccountId),
    categoryLabels[entry.categoryId] ?? entry.categoryId,
    entry.note.trim(),
  ].join('|');
}

/// 返回 [imported] 中与 [existing] 指纹相同的条目 id。
///
/// 只返回导入侧 id，供预览页默认排除；不修改任何数据。
Set<String> findDuplicateImportEntryIds({
  required Iterable<LedgerEntry> imported,
  required Iterable<LedgerEntry> existing,
  required Map<String, String> accountNames,
  required Map<String, String> categoryLabels,
}) {
  final existingFingerprints = <String>{
    for (final entry in existing)
      importEntryFingerprint(
        entry,
        accountNames: accountNames,
        categoryLabels: categoryLabels,
      ),
  };
  return <String>{
    for (final entry in imported)
      if (existingFingerprints.contains(
        importEntryFingerprint(
          entry,
          accountNames: accountNames,
          categoryLabels: categoryLabels,
        ),
      ))
        entry.id,
  };
}
