import 'dart:typed_data';

import 'package:basketball_academy/core/errors/exceptions.dart';
import 'package:basketball_academy/core/errors/failures.dart';
import 'package:basketball_academy/features/subscription/data/datasources/subscription_remote_datasource.dart';
import 'package:basketball_academy/features/subscription/domain/entities/academy_debts_entity.dart';
import 'package:basketball_academy/features/subscription/domain/entities/receipt_entity.dart';
import 'package:basketball_academy/features/subscription/domain/entities/subscription_entity.dart';
import 'package:basketball_academy/features/subscription/domain/repositories/subscription_repository.dart';
import 'package:dartz/dartz.dart';

class SubscriptionRepositoryImpl implements SubscriptionRepository {
  final SubscriptionRemoteDatasource _remoteDatasource;

  SubscriptionRepositoryImpl(
      {required SubscriptionRemoteDatasource remoteDatasource})
      : _remoteDatasource = remoteDatasource;

  @override
  Future<Either<Failure, List<SubscriptionEntity>>> getSubscriptionsByPlayer({
    required String playerId,
    String? status,
  }) async {
    try {
      final models = await _remoteDatasource.getSubscriptionsByPlayer(
        playerId: playerId,
        status: status,
      );
      return Right(models.map((m) => m.toEntity()).toList());
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<
      Either<
          Failure,
          ({
            List<SubscriptionEntity> subscriptions,
            int total,
            int page,
            int totalPages,
          })>> getSubscriptionsByAcademy({
    required String academyId,
    String? type,
    String? status,
    String? playerId,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final result = await _remoteDatasource.getSubscriptionsByAcademy(
        academyId: academyId,
        type: type,
        status: status,
        playerId: playerId,
        page: page,
        limit: limit,
      );
      return Right((
        subscriptions: result.subscriptions.map((m) => m.toEntity()).toList(),
        total: result.total,
        page: result.page,
        totalPages: result.totalPages,
      ));
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<Either<Failure, SubscriptionEntity>> getSubscriptionById(
      String id) async {
    try {
      final model = await _remoteDatasource.getSubscriptionById(id);
      return Right(model.toEntity());
    } on NotFoundException {
      return const Left(NotFoundFailure());
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<Either<Failure, SubscriptionEntity>> createSubscription({
    required String playerId,
    required String type,
    required double amount,
    required DateTime startDate,
    required DateTime endDate,
    String? notes,
    int? sessionsLimit,
    String? academyId,
    double? paidAmount,
    String? paymentMethod,
    double? discountAmount,
    String? discountReason,
  }) async {
    try {
      final model = await _remoteDatasource.createSubscription(
        playerId: playerId,
        type: type,
        amount: amount,
        startDate: startDate,
        endDate: endDate,
        notes: notes,
        sessionsLimit: sessionsLimit,
        academyId: academyId,
        paidAmount: paidAmount,
        paymentMethod: paymentMethod,
        discountAmount: discountAmount,
        discountReason: discountReason,
      );
      return Right(model.toEntity());
    } on ValidationException catch (e) {
      return Left(ValidationFailure(message: e.message));
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  /// غلاف موحّد لتحويل الاستثناءات إلى Failure.
  Future<Either<Failure, T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Right(await run());
    } on ValidationException catch (e) {
      return Left(ValidationFailure(message: e.message));
    } on NotFoundException {
      return const Left(NotFoundFailure());
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<Either<Failure, SubscriptionEntity>> addPayment({
    required String subscriptionId,
    required double amount,
    String method = 'cash',
    DateTime? date,
    String? note,
  }) =>
      _guard(() async => (await _remoteDatasource.addPayment(
            subscriptionId: subscriptionId,
            amount: amount,
            method: method,
            date: date,
            note: note,
          ))
              .toEntity());

  @override
  Future<Either<Failure, SubscriptionEntity>> deletePayment({
    required String subscriptionId,
    required String paymentId,
  }) =>
      _guard(() async => (await _remoteDatasource.deletePayment(
            subscriptionId: subscriptionId,
            paymentId: paymentId,
          ))
              .toEntity());

  @override
  Future<Either<Failure, AcademyDebtsEntity>> getAcademyDebts(
          String academyId) =>
      _guard(() => _remoteDatasource.getAcademyDebts(academyId));

  @override
  Future<Either<Failure, ReceiptEntity>> getReceipt({
    required String subscriptionId,
    required String paymentId,
  }) =>
      _guard(() => _remoteDatasource.getReceipt(
            subscriptionId: subscriptionId,
            paymentId: paymentId,
          ));

  @override
  Future<Either<Failure, SubscriptionEntity>> freezeSubscription({
    required String subscriptionId,
    required int days,
    String? startDate,
    String reason = 'other',
    String? note,
  }) =>
      _guard(() async => (await _remoteDatasource.freezeSubscription(
            subscriptionId: subscriptionId,
            days: days,
            startDate: startDate,
            reason: reason,
            note: note,
          ))
              .toEntity());

  @override
  Future<Either<Failure, String>> resumeSubscription(String subscriptionId) =>
      _guard(() async => (await _remoteDatasource.resumeSubscription(subscriptionId)).message);

  @override
  Future<Either<Failure, String>> shareReceiptImage({
    required String subscriptionId,
    required String paymentId,
    required Uint8List png,
  }) =>
      _guard(() => _remoteDatasource.shareReceiptImage(
            subscriptionId: subscriptionId,
            paymentId: paymentId,
            png: png,
          ));

  @override
  Future<Either<Failure, SubscriptionEntity>> updateNotes({
    required String id,
    required String notes,
  }) async {
    try {
      final model = await _remoteDatasource.updateNotes(id: id, notes: notes);
      return Right(model.toEntity());
    } on NotFoundException {
      return const Left(NotFoundFailure());
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<Either<Failure, void>> deleteSubscription(String id) async {
    try {
      await _remoteDatasource.deleteSubscription(id);
      return const Right(null);
    } on NotFoundException {
      return const Left(NotFoundFailure());
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> getRevenueSummary(
      String academyId) async {
    try {
      final data = await _remoteDatasource.getRevenueSummary(academyId);
      return Right(data);
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }

  @override
  Future<Either<Failure, Map<String, String>>> getAcademyPlayerStatusMap(
      String academyId) async {
    try {
      final data = await _remoteDatasource.getAcademyPlayerStatusMap(academyId);
      return Right(data);
    } on UnauthorizedException {
      return const Left(UnauthorizedFailure());
    } on NetworkException {
      return const Left(NetworkFailure());
    } on TimeoutException {
      return const Left(TimeoutFailure());
    } on AppException catch (e) {
      return Left(ServerFailure(message: e.message));
    } catch (_) {
      return const Left(UnknownFailure());
    }
  }
}
