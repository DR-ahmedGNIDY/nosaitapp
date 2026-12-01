import 'package:basketball_academy/core/errors/failures.dart';
import 'package:basketball_academy/core/utils/usecase.dart';
import 'package:basketball_academy/features/groups/domain/entities/group_entity.dart';
import 'package:basketball_academy/features/groups/domain/repositories/groups_repository.dart';
import 'package:dartz/dartz.dart';

class UpdateGroupParams {
  final String id;
  final String? name;
  final String? ageGroup;
  final int? capacity;
  // حقول إضافية (مدرب المجموعة وسعرها الخاص) تُرسل كما هي.
  final Map<String, dynamic>? extra;
  final bool? isActive;
  final String? sportId;

  const UpdateGroupParams({
    required this.id,
    this.name,
    this.ageGroup,
    this.capacity,
    this.extra,
    this.isActive,
    this.sportId,
  });
}

class UpdateGroupUsecase extends UseCase<GroupEntity, UpdateGroupParams> {
  final GroupsRepository _repository;

  UpdateGroupUsecase(this._repository);

  @override
  Future<Either<Failure, GroupEntity>> call(UpdateGroupParams params) {
    return _repository.updateGroup(
      id: params.id,
      name: params.name,
      ageGroup: params.ageGroup,
      capacity: params.capacity,
      extra: params.extra,
      isActive: params.isActive,
      sportId: params.sportId,
    );
  }
}
