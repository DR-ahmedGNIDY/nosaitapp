import 'package:basketball_academy/core/errors/failures.dart';
import 'package:basketball_academy/features/groups/domain/entities/group_entity.dart';
import 'package:dartz/dartz.dart';

abstract class GroupsRepository {
  Future<
      Either<
          Failure,
          ({
            List<GroupEntity> groups,
            int total,
            int page,
            int totalPages,
          })>> getGroups({
    String? academyId,
    String? sportId,
    int page = 1,
    int limit = 20,
  });

  Future<Either<Failure, List<GroupEntity>>> getGroupsByAcademy({
    required String academyId,
    String? sportId,
  });

  Future<Either<Failure, List<GroupEntity>>> getGroupsBySport(String sportId);

  Future<Either<Failure, GroupEntity>> getGroupById(String id);

  Future<Either<Failure, GroupEntity>> createGroup({
    required String name,
    String? academyId,
    String? sportId,
    String? ageGroup,
    int? capacity,
    Map<String, dynamic>? extra,
  });

  Future<Either<Failure, GroupEntity>> updateGroup({
    required String id,
    String? name,
    String? ageGroup,
    int? capacity,
    Map<String, dynamic>? extra,
    bool? isActive,
    String? sportId,
  });

  Future<Either<Failure, void>> deleteGroup(String id);

  Future<Either<Failure, void>> reorderGroups({
    required String academyId,
    required List<String> orderedIds,
  });
}
