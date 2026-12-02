/// Leitura de valores vindos da API ou do banco local.
library;

int? readInt(dynamic value) => (value as num?)?.toInt();

double? readDouble(dynamic value) => (value as num?)?.toDouble();

DateTime? readDateTime(dynamic value) =>
    value == null ? null : DateTime.parse(value as String).toUtc();

String? writeDateTime(DateTime? value) => value?.toUtc().toIso8601String();

/// O servidor aceita no máximo duas casas decimais.
double? writeDecimal(double? value) => value == null ? null : (value * 100).round() / 100;

List<Map<String, dynamic>> readMaps(dynamic value) =>
    [for (final item in value as List? ?? const []) Map<String, dynamic>.from(item as Map)];
