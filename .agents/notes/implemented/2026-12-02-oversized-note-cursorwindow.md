# 超长备注撞上 CursorWindow：迁移与冷启动读取改为不整行读大文本

**结论**：Issue 134 的「无法打开数据」不是账目数据损坏，而是 Android `CursorWindow` 的单行 2MB 上限：v21 金额迁移用 `SELECT *` 分页读 `entries`，一条超长备注让查询抛 `Row too big`，`onUpgrade` 事务回滚，应用永远进不去。修复分三层：迁移改为 SQLite 内部 `INSERT ... SELECT` 整表拷贝 + 小列回读更新；冷启动读取对 `note`/`tag_ids` 等文本列先预览 + 分块读回；CSV 解析只在字段开头识别引号，并给字段/备注加上限。

## 背景

- 报错：`DatabaseException(Row too big to fit into CursorWindow requiredPos=0, totalRows=139)`，SQL 是 `SELECT * FROM entries LIMIT 2000 OFFSET 0`，栈在 `_migrateEntryAmountsToMinorUnits`。
- `CursorWindow` 默认 2048KB（AOSP `config_cursorWindowSize`）；`totalRows > 0 && addedRows == 0` 表示第一行都装不进去。`entries` 里唯一无界文本是 `note`。
- v20（日历日）与 v21（整数最小单位）迁移都用了 `db.query('entries', limit: 2000, offset: 0)`，`accounts`/`recurring_rules` 的 v21 迁移同样全列读取；迁移跑在 `onUpgrade` 事务里，失败即回滚，重试每次都失败。
- 只修迁移不够：迁移成功后 `SqliteLedgerRepository.loadEntries()` 仍是 `SELECT *`，会在 controller 阶段以同样方式再挂一次。

## 备选方案

1. **只把分页改小 / 加 LIMIT 1**：不解决问题。单行超过窗口时，哪怕只查这一行也会抛。
2. **迁移前用 SQL 把超长备注截断**：能快速放行，但会不可逆地删用户数据，且没有解决导入解析和后续写入的来源问题。
3. **调大 CursorWindow**：sqflite/Android 没有暴露按查询设置窗口大小的入口，不可行。
4. **不改已发布的迁移，只加一个新的 v22 段**：v21 会先执行并失败，v22 永远到不了。

## 决定

- v20/v21 的表重建改为 `_copySharedColumns`：在 SQLite 内部 `INSERT INTO target (...) SELECT ... FROM source` 整表拷贝（`note`/`tag_ids` 不经过 Dart），再只回读金额/日期所需小列，按 `id` 批量 `UPDATE`。目标表新增的 NOT NULL 列（v20 的 `occurred_date`/`occurred_time`）先用占位值，随后更新。
- `SqliteLedgerRepository` 的用户文本读取（entries/books/accounts/account_groups/categories/tags/recurring_rules）统一走 `_loadRowsWithChunkedText`：先 `substr(column, 1, 100000)` + `length(column)`，只有超长行才按 `substr` 分块读回完整内容。列表/模型仍拿到完整数据。
- `parseCsv` 只在字段开头识别引号；未加引号字段中间的 `"` 按字面量处理。单字段/TSV 行超过 100k 字符抛 `FormatException`。
- 备注输入（交易/退款/账户/周期规则/还款）上限 10k 字符（`kMaxNoteLength`）。
- **已发布迁移的例外**：v20/v21 已随 1.22.3 发布，但只有改它们的读取方式才能让卡住的用户升上来；本次不改 schema、不改迁移结果数据，已升到 v21 的用户不会重跑。这是对 AGENTS「禁止回改已发布历史迁移」的一次针对性例外，理由记录在此。

## 代价 / 风险

- 迁移会多一次整表 `INSERT ... SELECT` 和一次小列扫描；对 139 条交易可忽略，大账本是线性开销，仍在事务内。
- 冷启动对每张文本表多一次 `PRAGMA table_info` 与 `length()` 计算；只有超长行才产生额外分块查询。
- ffi 没有 CursorWindow 语义，因此在 `test/migration_matrix_test.dart` 增加了「守卫库」：迁移对 entries/accounts/recurring_rules 的任何无 `columns` 查询直接失败；另加 3MB 备注的迁移/读取往返测试。
- CSV 字段上限 100k 是防御值，正常账单不会接近；超限会以导入错误呈现，而不是静默截断。

## 验证

- `test/migration_matrix_test.dart`：超长备注 v20/v21 迁移守卫 + 全历史迁移矩阵。
- `test/oversized_note_test.dart`：交易/账户 3MB 备注分块读取完整还原。
- `test/transaction_import_test.dart`：字段中间引号不吞行、超长字段/TSV 行报错。
- 真机：构造含 3MB 备注的 v19/v20 库，覆盖安装修复版，确认可以打开且备注完整（CI release APK）。
