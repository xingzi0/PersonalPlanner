import 'package:flutter/services.dart';

/// 时间输入：只接受数字，输入两位后自动补冒号，最多四位（HHmm）。
class TimeInputFormatter extends TextInputFormatter {
  const TimeInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.length > 4 ? digits.substring(0, 4) : digits;
    final text = limited.length <= 2
        ? limited
        : '${limited.substring(0, 2)}:${limited.substring(2)}';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// 宽容解析时间：1~4 位数字即可，不足的分钟按 0 补全。
/// 例如 9 -> 09:00，09 -> 09:00，090 -> 09:00，0900 -> 09:00。
String? normalizePlanTime(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  final hour = int.tryParse(
    digits.length <= 2 ? digits : digits.substring(0, 2),
  );
  if (hour == null || hour < 0 || hour > 23) return null;
  var minute = 0;
  if (digits.length == 3) {
    minute = int.parse(digits.substring(2)) * 10;
  } else if (digits.length >= 4) {
    minute = int.parse(digits.substring(2, 4));
  }
  if (minute < 0 || minute > 59) return null;
  return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
