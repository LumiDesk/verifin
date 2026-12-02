/// 列表 / 摘要里的长文本预览。
///
/// 备注可能存着一条超过 Android CursorWindow 2MB 上限的历史数据。直接把它塞进
/// `Text` 会让布局按整段文本排版，即使冷启动能读出来也会明显卡顿（Issue 134）。
/// 这里只取前 [maxLength] 个 Unicode 码点，完整内容仍保留在模型与详情 / 编辑入口。
String notePreview(String note, {int maxLength = 120}) {
  if (note.length <= maxLength) {
    return note;
  }
  final buffer = StringBuffer();
  var count = 0;
  for (final rune in note.runes) {
    if (count == maxLength) {
      break;
    }
    buffer.writeCharCode(rune);
    count++;
  }
  return '$buffer…';
}
