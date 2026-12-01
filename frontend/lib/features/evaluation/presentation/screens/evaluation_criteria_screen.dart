import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/constants/app_strings.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/errors/exceptions.dart';
import 'package:basketball_academy/core/network/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';

/// بند تقييم من إعداد الأكاديمية.
class EvaluationCriterion {
  final String? key; // null = بند جديد (المفتاح يولّده الخادم)
  final String label;
  const EvaluationCriterion({this.key, required this.label});

  Map<String, dynamic> toJson() => {if (key != null) 'key': key, 'label': label};
}

/// البنود الافتراضية (سيرفر قديم بلا المسار).
const kDefaultCriteria = [
  EvaluationCriterion(key: 'fitness', label: AppStrings.fitnessScore),
  EvaluationCriterion(key: 'basicSkills', label: AppStrings.basicSkillsScore),
  EvaluationCriterion(key: 'attack', label: AppStrings.attackScore),
  EvaluationCriterion(key: 'defense', label: AppStrings.defenseScore),
  EvaluationCriterion(key: 'commitment', label: AppStrings.commitmentScore),
];

/// بنود الأكاديمية + هل الخادم يدعم البنود المخصّصة.
typedef CriteriaState = ({List<EvaluationCriterion> criteria, bool supported});

final evaluationCriteriaProvider =
    FutureProvider.autoDispose.family<CriteriaState, String>((ref, academyId) async {
  try {
    final res = await sl<ApiClient>().get<Map<String, dynamic>>(
      '/evaluations/criteria',
      queryParameters: {'academyId': academyId},
    );
    final list = ((res.data?['data'] as Map?)?['criteria'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => EvaluationCriterion(key: m['key']?.toString(), label: m['label']?.toString() ?? ''))
        .where((c) => c.key != null && c.label.isNotEmpty)
        .toList();
    if (list.isEmpty) return (criteria: kDefaultCriteria, supported: true);
    return (criteria: list, supported: true);
  } catch (_) {
    // سيرفر قديم بلا /evaluations/criteria ⇒ البنود الخمسة والحقول القديمة.
    return (criteria: kDefaultCriteria, supported: false);
  }
});

const int kMaxCriteria = 8;

/// شاشة "بنود التقييم" لمدير الأكاديمية: إعادة تسمية/إضافة/حذف/ترتيب.
/// التقييمات القديمة تفضل بأسماء بنودها وقت التقييم.
class EvaluationCriteriaScreen extends ConsumerStatefulWidget {
  final String academyId;
  const EvaluationCriteriaScreen({super.key, required this.academyId});

  @override
  ConsumerState<EvaluationCriteriaScreen> createState() => _EvaluationCriteriaScreenState();
}

class _Item {
  final String? key;
  final TextEditingController controller;
  _Item(this.key, String label) : controller = TextEditingController(text: label);
}

class _EvaluationCriteriaScreenState extends ConsumerState<EvaluationCriteriaScreen> {
  final _formKey = GlobalKey<FormState>();
  List<_Item>? _items;
  bool _saving = false;

  @override
  void dispose() {
    for (final i in _items ?? const <_Item>[]) {
      i.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final labels = _items!.map((i) => i.controller.text.trim()).toList();
    if (labels.toSet().length != labels.length) {
      _toast('فيه بند مكرر', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await sl<ApiClient>().put('/evaluations/criteria', data: {
        'academyId': widget.academyId,
        'criteria': [
          for (final i in _items!) EvaluationCriterion(key: i.key, label: i.controller.text.trim()).toJson(),
        ],
      });
      ref.invalidate(evaluationCriteriaProvider(widget.academyId));
      if (!mounted) return;
      _toast('تم حفظ بنود التقييم');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e is AppException ? e.message : 'تعذّر الحفظ', error: true);
    }
  }

  void _toast(String msg, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: error ? AppColors.error : AppColors.success),
      );

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(evaluationCriteriaProvider(widget.academyId));
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('بنود التقييم'), centerTitle: true),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('تعذّر التحميل')),
        data: (state) {
          if (!state.supported) {
            return const Center(child: Text('السيرفر لا يدعم تعديل البنود بعد'));
          }
          _items ??= [for (final c in state.criteria) _Item(c.key, c.label)];
          final items = _items!;
          return Form(
            key: _formKey,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.all(16.r),
                  child: const Text(
                    'غيّر أسماء البنود أو ضيف/احذف (حتى 8 بنود، الدرجة من 1 لـ 10). '
                    'التقييمات القديمة هتفضل بأسماء بنودها وقت ما اتعملت.',
                    style: TextStyle(color: AppColors.grey600),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: EdgeInsets.symmetric(horizontal: 12.w),
                    itemCount: items.length,
                    onReorderItem: (from, to) => setState(() {
                      items.insert(to, items.removeAt(from));
                    }),
                    itemBuilder: (_, i) => Card(
                      key: ObjectKey(items[i]),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                        child: Row(
                          children: [
                            const Icon(Icons.drag_indicator, color: AppColors.grey400),
                            Gap(6.w),
                            Expanded(
                              child: TextFormField(
                                controller: items[i].controller,
                                maxLength: 40,
                                decoration: InputDecoration(
                                  labelText: 'البند ${i + 1}',
                                  counterText: '',
                                ),
                                validator: (v) =>
                                    (v ?? '').trim().length < 2 ? 'اسم البند حرفين على الأقل' : null,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: AppColors.error),
                              tooltip: 'حذف البند',
                              onPressed: items.length <= 1
                                  ? null
                                  : () => setState(() => items.removeAt(i).controller.dispose()),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(16.r),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: items.length >= kMaxCriteria
                              ? null
                              : () => setState(() => items.add(_Item(null, ''))),
                          icon: const Icon(Icons.add),
                          label: const Text('إضافة بند'),
                        ),
                      ),
                      Gap(12.w),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _saving ? null : _save,
                          child: _saving
                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('حفظ'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
