/// 应用内实体 id 生成器。
///
/// 形态：`前缀_微秒时间戳_单调序号`。id 是纯标识、不承载语义；分类等需要语义的
/// 地方一律比较 `Category.key`。页面、Controller 与迁移代码共用这一个入口，避免
/// 同一微秒生成相同 id（删一个会连带删同 id 的实体）。
library;

int _sequence = 0;

String newEntityId(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
