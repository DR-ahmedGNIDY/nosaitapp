import 'package:equatable/equatable.dart';

/// درجة بند واحد (بالاسم وقت التقييم).
class EvaluationScore extends Equatable {
  final String key;
  final String label;
  final double value;

  const EvaluationScore({required this.key, required this.label, required this.value});

  @override
  List<Object?> get props => [key, label, value];
}

class EvaluationEntity extends Equatable {
  final String id;
  final String academyId;
  final String playerId;
  final String? playerName;
  final String? playerCode;
  final String evaluatorId;
  final String? evaluatorName;
  final DateTime evaluationDate;
  final double fitness;
  final double basicSkills;
  final double attack;
  final double defense;
  final double commitment;
  final double average;
  /// بنود التقييم (مخصّصة لكل أكاديمية؛ القديم = الخمسة).
  final List<EvaluationScore> scores;
  final String? notes;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const EvaluationEntity({
    required this.id,
    required this.academyId,
    required this.playerId,
    this.playerName,
    this.playerCode,
    required this.evaluatorId,
    this.evaluatorName,
    required this.evaluationDate,
    required this.fitness,
    required this.basicSkills,
    required this.attack,
    required this.defense,
    required this.commitment,
    required this.average,
    this.notes,
    this.scores = const [],
    required this.createdAt,
    this.updatedAt,
  });

  /// الاسم المعروض في التقارير: اسم اللاعب، ثم كوده، ثم معرّفه كحل أخير.
  String get playerLabel => playerName ?? playerCode ?? playerId;

  String get gradeLabel {
    if (average >= 8) return 'ممتاز';
    if (average >= 6) return 'جيد';
    return 'يحتاج تحسين';
  }

  @override
  List<Object?> get props => [
        id,
        academyId,
        playerId,
        playerName,
        playerCode,
        evaluatorId,
        evaluatorName,
        evaluationDate,
        fitness,
        basicSkills,
        attack,
        defense,
        commitment,
        average,
        notes,
        scores,
        createdAt,
        updatedAt,
      ];
}

/// أعمدة تقارير التقييمات: كل البنود الموجودة في التقييمات (اتحاد المفاتيح) بترتيب
/// أول ظهور، والاسم من أحدث تقييم فيه البند (التقييمات مرتّبة من الأحدث).
List<({String key, String label})> evaluationColumns(List<EvaluationEntity> evals) {
  final seen = <String, String>{};
  for (final e in evals) {
    for (final s in e.scores) {
      seen.putIfAbsent(s.key, () => s.label);
    }
  }
  return [for (final e in seen.entries) (key: e.key, label: e.value)];
}

/// درجة بند في تقييم (null لو البند مش في التقييم ده).
double? scoreOf(EvaluationEntity e, String key) {
  for (final s in e.scores) {
    if (s.key == key) return s.value;
  }
  return null;
}
