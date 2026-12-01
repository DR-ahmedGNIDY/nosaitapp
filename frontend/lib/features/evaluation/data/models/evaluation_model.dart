import 'package:basketball_academy/core/constants/app_strings.dart';
import 'package:basketball_academy/features/evaluation/domain/entities/evaluation_entity.dart';
import 'package:json_annotation/json_annotation.dart';

part 'evaluation_model.g.dart';

@JsonSerializable()
// ignore: must_be_immutable
class EvaluationModel {
  @JsonKey(name: '_id')
  final String id;
  final String academyId;
  final String playerId;
  // اسم/كود اللاعب — يصلان فقط من قوائم الأكاديمية (populate)، وإلا null.
  final String? playerName;
  final String? playerCode;
  @JsonKey(name: 'evaluatorId')
  final dynamic evaluatorRaw;
  final DateTime evaluationDate;
  final double fitness;
  final double basicSkills;
  final double attack;
  final double defense;
  final double commitment;
  final double average;
  final String? notes;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;
  @JsonKey(name: 'updated_at')
  final DateTime? updatedAt;

  EvaluationModel({
    required this.id,
    required this.academyId,
    required this.playerId,
    this.playerName,
    this.playerCode,
    required this.evaluatorRaw,
    required this.evaluationDate,
    required this.fitness,
    required this.basicSkills,
    required this.attack,
    required this.defense,
    required this.commitment,
    required this.average,
    this.notes,
    required this.createdAt,
    this.updatedAt,
  });

  // آمن من null: مقيِّم محذوف/غير معروف كان يُسقط قراءة التقييم كلها (cast).
  String get evaluatorId => evaluatorRaw is Map
      ? ((evaluatorRaw as Map)['_id']?.toString() ?? '')
      : (evaluatorRaw?.toString() ?? '');

  /// بنود التقييم من الخادم؛ لو مش موجودة (سيرفر قديم) نبنيها من الحقول الخمسة.
  @JsonKey(includeFromJson: false, includeToJson: false)
  List<EvaluationScore> scores = const [];

  static List<EvaluationScore> parseScores(Map<String, dynamic> json) {
    final raw = json['scores'];
    if (raw is List && raw.isNotEmpty) {
      return raw.whereType<Map>().map((m) => EvaluationScore(
            key: m['key']?.toString() ?? '',
            label: m['label']?.toString() ?? '',
            value: (m['value'] as num?)?.toDouble() ?? 0,
          )).toList();
    }
    const legacy = [
      ('fitness', AppStrings.fitnessScore),
      ('basicSkills', AppStrings.basicSkillsScore),
      ('attack', AppStrings.attackScore),
      ('defense', AppStrings.defenseScore),
      ('commitment', AppStrings.commitmentScore),
    ];
    return [
      for (final (k, label) in legacy)
        if (json[k] is num) EvaluationScore(key: k, label: label, value: (json[k] as num).toDouble()),
    ];
  }

  String? get evaluatorName => evaluatorRaw is Map
      ? (evaluatorRaw as Map)['name']?.toString()
      : null;

  factory EvaluationModel.fromJson(Map<String, dynamic> json) =>
      _$EvaluationModelFromJson(json)..scores = parseScores(json);

  Map<String, dynamic> toJson() => _$EvaluationModelToJson(this);

  EvaluationEntity toEntity() => EvaluationEntity(
        id: id,
        academyId: academyId,
        playerId: playerId,
        playerName: playerName,
        playerCode: playerCode,
        evaluatorId: evaluatorId,
        evaluatorName: evaluatorName,
        evaluationDate: evaluationDate,
        fitness: fitness,
        basicSkills: basicSkills,
        attack: attack,
        defense: defense,
        commitment: commitment,
        average: average,
        notes: notes,
        scores: scores,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}
