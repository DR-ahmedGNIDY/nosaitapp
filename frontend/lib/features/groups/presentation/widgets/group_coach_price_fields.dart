import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/network/api_client.dart';
import 'package:basketball_academy/features/academy/presentation/providers/currency_provider.dart';
import 'package:basketball_academy/features/auth/presentation/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// موظف يصلح كمدرب للمجموعة (من GET /groups/coach-options).
class CoachOption {
  final String id;
  final String fullName;
  final String position;

  const CoachOption({required this.id, required this.fullName, this.position = ''});

  factory CoachOption.fromJson(Map<String, dynamic> json) => CoachOption(
        id: json['_id']?.toString() ?? '',
        fullName: json['fullName']?.toString() ?? '',
        position: json['position']?.toString() ?? '',
      );
}

/// قائمة الموظفين النشطين لاختيار المدرب (المدربون أولاً — يرتّبها الخادم).
final coachOptionsProvider =
    FutureProvider.autoDispose.family<List<CoachOption>, String>((ref, academyId) async {
  final res = await sl<ApiClient>().get<Map<String, dynamic>>(
    '/groups/coach-options',
    queryParameters: {'academyId': academyId},
  );
  final list = (res.data?['data'] as List<dynamic>? ?? const []);
  return list
      .map((e) => CoachOption.fromJson(Map<String, dynamic>.from(e as Map)))
      .where((c) => c.id.isNotEmpty)
      .toList();
});

/// هل يقدر المستخدم الحالي يحدد سعر المجموعة؟ (مدير الأكاديمية / super_admin فقط)
bool canSetGroupPrice(WidgetRef ref) {
  final user = ref.read(authStateProvider).valueOrNull?.user;
  return user != null && (user.isSuperAdmin || user.isAcademyAdmin);
}

/// حالة حقول المدرب والسعر في شاشتي الإنشاء والتعديل.
class GroupCoachPriceController {
  String? coachId;
  bool priceEnabled;
  final TextEditingController priceController;

  GroupCoachPriceController({this.coachId, this.priceEnabled = false, double? price})
      : priceController = TextEditingController(
          text: price == null ? '' : _formatPrice(price),
        );

  static String _formatPrice(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  double? get price => double.tryParse(priceController.text.trim());

  /// الحقول المرسلة للخادم. السعر يُرسل فقط لمن يملك صلاحيته.
  Map<String, dynamic> toExtra({required bool includePrice}) => {
        'coachId': coachId,
        if (includePrice) 'customPriceEnabled': priceEnabled,
        if (includePrice) 'customPrice': priceEnabled ? price : null,
      };

  void dispose() => priceController.dispose();
}

/// حقلا "المدرب" و"تخصيص سعر اشتراك للمجموعة".
class GroupCoachPriceFields extends ConsumerStatefulWidget {
  final GroupCoachPriceController controller;
  final String academyId;

  const GroupCoachPriceFields({
    super.key,
    required this.controller,
    required this.academyId,
  });

  @override
  ConsumerState<GroupCoachPriceFields> createState() => _GroupCoachPriceFieldsState();
}

class _GroupCoachPriceFieldsState extends ConsumerState<GroupCoachPriceFields> {
  GroupCoachPriceController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final coachesAsync = ref.watch(coachOptionsProvider(widget.academyId));
    final currency = ref.watch(academyCurrencyLabelProvider(widget.academyId));
    final canPrice = canSetGroupPrice(ref);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        coachesAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const Text(
            'تعذّر تحميل قائمة المدربين',
            style: TextStyle(color: AppColors.error),
          ),
          data: (coaches) {
            // المدرب المحفوظ لم يعد في القائمة (موظف محذوف) ⇒ نعرضه "بدون مدرب".
            final selected = coaches.any((x) => x.id == c.coachId) ? c.coachId : null;
            return DropdownButtonFormField<String?>(
              initialValue: selected,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'المدرب (اختياري)',
                helperText: coaches.isEmpty ? 'أضف المدربين من شاشة الموظفين أولاً' : null,
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('بدون مدرب')),
                for (final x in coaches)
                  DropdownMenuItem<String?>(
                    value: x.id,
                    child: Text(
                      x.position.isEmpty ? x.fullName : '${x.fullName} — ${x.position}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => c.coachId = v),
            );
          },
        ),
        const SizedBox(height: 16),
        if (canPrice) ...[
          SwitchListTile(
            title: const Text('تخصيص سعر اشتراك للمجموعة'),
            subtitle: const Text('يتملي تلقائياً عند تسجيل/تجديد اشتراك لاعب في المجموعة'),
            value: c.priceEnabled,
            onChanged: (v) => setState(() => c.priceEnabled = v),
            contentPadding: EdgeInsets.zero,
          ),
          if (c.priceEnabled)
            TextFormField(
              controller: c.priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
              decoration: InputDecoration(
                labelText: 'سعر الاشتراك',
                suffixText: currency,
                prefixIcon: const Icon(Icons.sell_outlined),
              ),
              validator: (v) {
                if (!c.priceEnabled) return null;
                final p = double.tryParse(v?.trim() ?? '');
                if (p == null || p < 0) return 'اكتب سعر صحيح';
                return null;
              },
            ),
        ] else if (c.priceEnabled && c.price != null)
          Text(
            'سعر اشتراك المجموعة: ${c.priceController.text} $currency',
            style: const TextStyle(color: AppColors.grey600),
          ),
      ],
    );
  }
}
