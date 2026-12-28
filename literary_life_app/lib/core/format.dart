import 'package:flutter/widgets.dart' show StringCharacters;

String _two(int value) => value.toString().padLeft(2, '0');

const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

/// 2026.12.28
String formatDate(DateTime time) => '${time.year}.${_two(time.month)}.${_two(time.day)}';

/// 2026.12.28 09:05
String formatDateTime(DateTime time) =>
    '${formatDate(time)} ${_two(time.hour)}:${_two(time.minute)}';

/// 12 月 28 日　星期一
String formatFullDay(DateTime time) =>
    '${time.month} 月 ${time.day} 日　星期${_weekdays[time.weekday - 1]}';

/// 12.21 – 12.28；跨年時補上年份。
String formatRange(DateTime start, DateTime end) {
  final first = '${_two(start.month)}.${_two(start.day)}';
  final last = '${_two(end.month)}.${_two(end.day)}';
  return start.year == end.year ? '$first – $last' : '${formatDate(start)} – ${formatDate(end)}';
}

/// 剛剛、5 分鐘前、昨天…；超過一週改為日期。
String formatRelative(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final elapsed = current.difference(time);
  if (elapsed.inMinutes < 1) return '剛剛';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} 分鐘前';
  final days = DateTime.utc(
    current.year,
    current.month,
    current.day,
  ).difference(DateTime.utc(time.year, time.month, time.day)).inDays;
  if (days == 0) return '${elapsed.inHours} 小時前';
  if (days == 1) return '昨天';
  if (days < 7) return '$days 天前';
  return time.year == current.year ? '${time.month} 月 ${time.day} 日' : formatDate(time);
}

/// 01:05
String formatDuration(Duration duration) =>
    '${_two(duration.inMinutes)}:${_two(duration.inSeconds.remainder(60))}';

/// 字數：不計空白，與中文寫作的習慣一致。
int countCharacters(String text) => text.replaceAll(RegExp(r'\s'), '').characters.length;

/// 頭像上的一個字。以字素切割，暱稱開頭是表情符號時不會顯示成亂碼。
String initialOf(String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty ? '拾' : trimmed.characters.first;
}
