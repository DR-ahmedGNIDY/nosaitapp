import 'package:basketball_academy/features/evaluation/data/models/evaluation_model.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json({Object? evaluatorId, bool withPlayerId = true}) => {
      '_id': 'e1',
      'academyId': 'a1',
      if (withPlayerId) 'playerId': 'p1',
      if (evaluatorId != null) 'evaluatorId': evaluatorId,
      'evaluationDate': '2026-11-28T00:00:00.000Z',
      'fitness': 7,
      'basicSkills': 6,
      'attack': 8,
      'defense': 5,
      'commitment': 9,
      'average': 7,
      'created_at': '2026-11-28T10:00:00.000Z',
    };

void main() {
  test('populated evaluator {_id, name} gives id and name', () {
    final e = EvaluationModel.fromJson(
            _json(evaluatorId: {'_id': 'u1', 'name': 'كابتن أحمد'}))
        .toEntity();
    expect(e.evaluatorId, 'u1');
    expect(e.evaluatorName, 'كابتن أحمد');
  });

  test('plain evaluator id string still works', () {
    final e = EvaluationModel.fromJson(_json(evaluatorId: 'u2')).toEntity();
    expect(e.evaluatorId, 'u2');
    expect(e.evaluatorName, isNull);
  });

  test('missing evaluator / player id no longer throws', () {
    final e = EvaluationModel.fromJson(_json(withPlayerId: false)).toEntity();
    expect(e.evaluatorId, '');
    expect(e.playerId, '');
    expect(e.average, 7);
  });
}
