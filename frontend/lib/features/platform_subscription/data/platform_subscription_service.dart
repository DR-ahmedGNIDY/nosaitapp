import 'package:basketball_academy/core/network/api_client.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_records.dart';

/// خدمة إدارة اشتراكات المنصة (Super Admin فقط).
class PlatformSubscriptionService {
  final ApiClient _api;
  PlatformSubscriptionService(this._api);

  Future<List<Map<String, dynamic>>> list() async {
    final res = await _api.get<Map<String, dynamic>>('/platform/subscriptions');
    final data = (res.data as Map<String, dynamic>)['data'] as List<dynamic>;
    return data.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> activate({
    required String academyId,
    required String plan, // 'month' | 'year'
    required int maxPlayers,
    int? durationMonths, // 1 | 3 | 6 | 12 — يحسب منه Backend تاريخ النهاية
    bool? playerPortalEnabled,
    int? packageSize,
    double? amount,
    bool paid = false,
    String? paidOn,
    bool fromCurrentEnd = false,
    String? requestId,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/platform/subscriptions/$academyId/activate',
      data: {
        'plan': plan,
        'maxPlayers': maxPlayers,
        'paid': paid,
        if (packageSize != null) 'packageSize': packageSize,
        if (amount != null) 'amount': amount,
        if (paidOn != null) 'paidOn': paidOn,
        if (fromCurrentEnd) 'startFrom': 'currentEnd',
        if (requestId != null) 'requestId': requestId,
        if (durationMonths != null) 'durationMonths': durationMonths,
        if (playerPortalEnabled != null)
          'playerPortalEnabled': playerPortalEnabled,
      },
    );
    return (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
  }

  /// تبديل سريع لميزة بوابة اللاعب دون تغيير الاشتراك.
  Future<Map<String, dynamic>> setPlayerPortal({
    required String academyId,
    required bool enabled,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/platform/subscriptions/$academyId/player-portal',
      data: {'enabled': enabled},
    );
    return (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
  }

  /// المساعد الذكي (ميزة مدفوعة): تفعيل/تعطيل و/أو الحد اليومي للرسائل.
  Future<Map<String, dynamic>> setAiAssistant({
    required String academyId,
    bool? enabled,
    int? dailyLimit,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/platform/subscriptions/$academyId/ai-assistant',
      data: {
        if (enabled != null) 'enabled': enabled,
        if (dailyLimit != null) 'dailyLimit': dailyLimit,
      },
    );
    return (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> update({
    required String academyId,
    String? plan,
    int? maxPlayers,
    int? packageSize,
    int? durationMonths, // 1 | 3 | 6 | 12 — يُعاد حساب تاريخ النهاية منه
    String? status,
    bool? playerPortalEnabled,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/platform/subscriptions/$academyId',
      data: {
        if (plan != null) 'plan': plan,
        if (maxPlayers != null) 'maxPlayers': maxPlayers,
        if (packageSize != null) 'packageSize': packageSize,
        if (durationMonths != null) 'durationMonths': durationMonths,
        if (status != null) 'status': status,
        if (playerPortalEnabled != null)
          'playerPortalEnabled': playerPortalEnabled,
      },
    );
    return (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
  }

  /// سجل الاشتراكات. [state]: paid | unpaid | voided | null (الكل).
  Future<({List<PlatformRecord> rows, int total})> records({
    String search = '',
    String? state,
    String? from,
    String? to,
    int page = 1,
  }) async {
    final res = await _api.get<Map<String, dynamic>>(
      '/platform/subscriptions/records',
      queryParameters: {
        'page': page,
        if (search.isNotEmpty) 'search': search,
        if (state != null) 'state': state,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
      },
    );
    final body = res.data as Map<String, dynamic>;
    return (
      rows: [
        for (final e in body['data'] as List<dynamic>)
          PlatformRecord.fromJson(e as Map<String, dynamic>),
      ],
      total: ((body['meta'] as Map<String, dynamic>)['total'] as num).toInt(),
    );
  }

  /// تعديل دفع سطر (paid/amount/paidOn) أو إلغاؤه (voided).
  Future<void> updateRecord(String id, Map<String, dynamic> data) async {
    await _api.patch<Map<String, dynamic>>('/platform/subscriptions/records/$id', data: data);
  }

  Future<List<CurrencyRevenue>> revenue({required String from, required String to}) async {
    final res = await _api.get<Map<String, dynamic>>(
      '/platform/subscriptions/revenue',
      queryParameters: {'from': from, 'to': to},
    );
    final data = (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return [
      for (final e in data['currencies'] as List<dynamic>)
        CurrencyRevenue.fromJson(e as Map<String, dynamic>),
    ];
  }

  Future<List<Map<String, dynamic>>> history(String academyId) async {
    final res = await _api.get<Map<String, dynamic>>(
      '/platform/subscriptions/$academyId/history',
    );
    final data = (res.data as Map<String, dynamic>)['data'] as List<dynamic>;
    return data.cast<Map<String, dynamic>>();
  }
}
