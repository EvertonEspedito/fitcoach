import '../core/format.dart';
import '../core/ids.dart';
import 'json.dart';

class Measurement {
  Measurement({String? id, required this.measuredOn, required this.weightKg})
      : id = id ?? newId();

  factory Measurement.fromJson(Map<String, dynamic> json) => Measurement(
        id: json['id'] as String?,
        // O histórico do servidor chama o campo de "date".
        measuredOn: parseDate((json['measured_on'] ?? json['date']) as String),
        weightKg: readDouble(json['weight_kg'])!,
      );

  final String id;
  final DateTime measuredOn;
  final double weightKg;

  Map<String, dynamic> toJson() => {
        'id': id,
        'measured_on': isoDate(measuredOn),
        'weight_kg': writeDecimal(weightKg),
      };
}
