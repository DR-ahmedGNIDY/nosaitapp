import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/features/evaluation/domain/entities/evaluation_entity.dart';
import 'package:basketball_academy/features/evaluation/domain/usecases/create_evaluation_usecase.dart';
import 'package:basketball_academy/features/evaluation/domain/usecases/delete_evaluation_usecase.dart';
import 'package:basketball_academy/features/evaluation/domain/usecases/get_evaluations_by_player_usecase.dart';
import 'package:basketball_academy/features/evaluation/domain/usecases/get_latest_evaluation_usecase.dart';
import 'package:basketball_academy/features/evaluation/domain/usecases/update_evaluation_usecase.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ---------------------------------------------------------------------------
// PlayerEvaluationsNotifier
// ---------------------------------------------------------------------------

typedef EvaluationsState = ({
  List<EvaluationEntity> evaluations,
  int total,
  int page,
  int totalPages,
});

class PlayerEvaluationsNotifier
    extends AsyncNotifier<EvaluationsState> {
  late String _playerId;
  late final GetEvaluationsByPlayerUsecase _getEvaluationsUsecase;
  late final CreateEvaluationUsecase _createEvaluationUsecase;
  late final UpdateEvaluationUsecase _updateEvaluationUsecase;
  late final DeleteEvaluationUsecase _deleteEvaluationUsecase;

  @override
  Future<EvaluationsState> build() async {
    _getEvaluationsUsecase = sl<GetEvaluationsByPlayerUsecase>();
    _createEvaluationUsecase = sl<CreateEvaluationUsecase>();
    _updateEvaluationUsecase = sl<UpdateEvaluationUsecase>();
    _deleteEvaluationUsecase = sl<DeleteEvaluationUsecase>();
    return (evaluations: <EvaluationEntity>[], total: 0, page: 1, totalPages: 1);
  }

  Future<void> setPlayer(String playerId) async {
    _playerId = playerId;
    await _load();
  }

  Future<void> _load() async {
    final requested = _playerId;
    state = const AsyncValue.loading();
    final next = await AsyncValue.guard(() => _fetchEvaluations());
    // الـ provider مشترك بين اللاعبين: تجاهل رداً قديماً لو اتفتح سجل لاعب
    // تاني أثناء الطلب (كان يظهر سجل اللاعب السابق).
    if (requested == _playerId) state = next;
  }

  Future<EvaluationsState> _fetchEvaluations({int page = 1}) async {
    final result = await _getEvaluationsUsecase(
      GetEvaluationsByPlayerParams(playerId: _playerId, page: page),
    );
    return result.fold(
      (failure) => throw Exception(failure.message),
      (data) => data,
    );
  }

  Future<void> refresh() => _load();

  Future<String?> createEvaluation({
    required double fitness,
    required double basicSkills,
    required double attack,
    required double defense,
    required double commitment,
    String? notes,
    List<Map<String, dynamic>>? scores,
    String? academyId,
    DateTime? evaluationDate,
    String? playerId,
  }) async {
    if (playerId != null) _playerId = playerId;
    final result = await _createEvaluationUsecase(
      CreateEvaluationParams(
        playerId: _playerId,
        fitness: fitness,
        basicSkills: basicSkills,
        attack: attack,
        defense: defense,
        commitment: commitment,
        notes: notes,
        scores: scores,
        academyId: academyId,
        evaluationDate: evaluationDate,
      ),
    );
    return result.fold(
      (failure) => failure.message,
      (_) {
        refresh();
        ref.invalidate(latestEvaluationProvider);
        return null;
      },
    );
  }

  Future<String?> updateEvaluation({
    required String id,
    double? fitness,
    double? basicSkills,
    double? attack,
    double? defense,
    double? commitment,
    String? notes,
    List<Map<String, dynamic>>? scores,
    DateTime? evaluationDate,
  }) async {
    final result = await _updateEvaluationUsecase(
      UpdateEvaluationParams(
        id: id,
        fitness: fitness,
        basicSkills: basicSkills,
        attack: attack,
        defense: defense,
        commitment: commitment,
        notes: notes,
        scores: scores,
        evaluationDate: evaluationDate,
      ),
    );
    return result.fold(
      (failure) => failure.message,
      (_) {
        refresh();
        ref.invalidate(latestEvaluationProvider);
        return null;
      },
    );
  }

  Future<String?> deleteEvaluation(String id) async {
    final result = await _deleteEvaluationUsecase(
      DeleteEvaluationParams(id: id),
    );
    return result.fold(
      (failure) => failure.message,
      (_) {
        refresh();
        ref.invalidate(latestEvaluationProvider);
        return null;
      },
    );
  }
}

final playerEvaluationsProvider =
    AsyncNotifierProvider<PlayerEvaluationsNotifier, EvaluationsState>(
  PlayerEvaluationsNotifier.new,
);

// ---------------------------------------------------------------------------
// Latest evaluation per player (FutureProvider.family)
// ---------------------------------------------------------------------------

final latestEvaluationProvider =
    FutureProvider.autoDispose.family<EvaluationEntity?, String>((ref, playerId) async {
  final usecase = sl<GetLatestEvaluationUsecase>();
  final result = await usecase(GetLatestEvaluationParams(playerId: playerId));
  // عند أي خطأ → null (لا توجد تقييمات) بدلاً من throw
  // هذا يضمن ظهور بطاقة التقييم دائماً مع زر "إضافة تقييم"
  return result.fold(
    (failure) => null,
    (entity) => entity,
  );
});
