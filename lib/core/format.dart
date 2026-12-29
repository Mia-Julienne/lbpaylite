import 'package:intl/intl.dart';

final _groupedInteger = NumberFormat('#,##0', 'en_US');
final _timeFormat = DateFormat('h:mm a', 'en');
final _dateTimeFormat = DateFormat('EEE d MMM, h:mm a', 'en');

String formatBalance(int xaf) {
  return '${_groupedInteger.format(xaf).replaceAll(',', '.')} XAF';
}

String formatSigned(int xaf) {
  final sign = xaf < 0 ? '-' : '+';
  return '$sign${_groupedInteger.format(xaf.abs())} XAF';
}

String formatWhen(DateTime value, {DateTime? now}) {
  final localValue = value.toLocal();
  final localNow = (now ?? DateTime.now()).toLocal();
  final valueDay = DateTime(localValue.year, localValue.month, localValue.day);
  final today = DateTime(localNow.year, localNow.month, localNow.day);

  if (valueDay == today) {
    return 'Today, ${_timeFormat.format(localValue)}';
  }
  if (valueDay == today.subtract(const Duration(days: 1))) {
    return 'Yesterday, ${_timeFormat.format(localValue)}';
  }
  return _dateTimeFormat.format(localValue);
}

String formatSavedAt(DateTime value) => _timeFormat.format(value.toLocal());
