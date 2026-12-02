/// Datas sem hora são representadas em UTC para as contas ignorarem horário de verão.
library;

const List<String> weekdayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

DateTime dateOnly(DateTime value) => DateTime.utc(value.year, value.month, value.day);

DateTime today() => dateOnly(DateTime.now());

String _two(int value) => value.toString().padLeft(2, '0');

String isoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${_two(value.month)}-${_two(value.day)}';

DateTime parseDate(String value) => dateOnly(DateTime.parse(value));

String formatDate(DateTime value) => '${_two(value.day)}/${_two(value.month)}/${value.year}';

String formatShortDate(DateTime value) => '${_two(value.day)}/${_two(value.month)}';

/// 75 vira "01:15"; a partir de uma hora, "1:02:03".
String formatClock(int seconds) {
  final hours = seconds ~/ 3600;
  final rest = '${_two(seconds % 3600 ~/ 60)}:${_two(seconds % 60)}';
  return hours > 0 ? '$hours:$rest' : rest;
}

String formatNumber(num? value) {
  if (value == null) return '-';
  final text = value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  return text.replaceAll('.', ',');
}

double? parseDecimal(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

const Map<String, String> _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'é': 'e', 'ê': 'e', 'è': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

/// Minúsculas e sem acentos, para a busca.
String normalizeText(String value) => value
    .toLowerCase()
    .split('')
    .map((char) => _accents[char] ?? char)
    .join()
    .trim();
