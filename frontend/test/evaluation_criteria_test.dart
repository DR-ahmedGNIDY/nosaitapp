import 'package:basketball_academy/features/evaluation/data/models/evaluation_model.dart';
import 'package:basketball_academy/features/evaluation/domain/entities/evaluation_entity.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json([Map<String, dynamic> extra = const {}]) => {
      '_id': 'e1',
      'academyId': 'a1',
      'playerId': 'p1',
      'evaluatorId': 'u1',
      'evaluationDate': '2026-12-01T00:00:00.000Z',
      'fitness': 6,
      'basicSkills': 7,
      'attack': 8,
      'defense': 9,
      'commitment': 10,
      'average': 8,
      'created_at': '2026-12-01T10:00:00.000Z',
      ...extra,
    };

void main() {
  test('custom criteria from the server, labels as at evaluation time', () {
    final e = EvaluationModel.fromJson(_json({
      'scores': [
        {'key': 'defense', 'label': 'الدفاع العميق', 'value': 9},
        {'key': 'c_1', 'label': 'الجانب الخططي', 'value': 7},
      ],
    })).toEntity();
    expect(e.scores.map((s) => s.label), ['الدفاع العميق', 'الجانب الخططي']);
    expect(scoreOf(e, 'c_1'), 7);
    expect(scoreOf(e, 'fitness'), isNull);
  });

  test('old server without scores ⇒ the five default criteria', () {
    final e = EvaluationModel.fromJson(_json()).toEntity();
    expect(e.scores.length, 5);
    expect(e.scores.first.label, 'اللياقة');
    expect(scoreOf(e, 'commitment'), 10);
  });

  test('report columns = union of criteria, first appearance order', () {
    final newer = EvaluationModel.fromJson(_json({
      'scores': [
        {'key': 'defense', 'label': 'الدفاع العميق', 'value': 9},
        {'key': 'c_1', 'label': 'الجانب الخططي', 'value': 7},
      ],
    })).toEntity();
    final older = EvaluationModel.fromJson(_json()).toEntity();
    final cols = evaluationColumns([newer, older]);
    expect(cols.map((c) => c.key), ['defense', 'c_1', 'fitness', 'basicSkills', 'attack', 'commitment']);
    expect(cols.first.label, 'الدفاع العميق');
  });
}
