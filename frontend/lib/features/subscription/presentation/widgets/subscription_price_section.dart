import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/constants/app_strings.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/network/api_client.dart';
import 'package:basketball_academy/features/auth/presentation/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';

/// السعر المقترح من الخادم: سعر مجموعة اللاعب الخاص، أو آخر سعر دفعه.
class SubscriptionDefaults {
  final double? suggestedAmount;
  final String? source; // 'group' | 'last' | null
  final String? groupName;

  const SubscriptionDefaults({this.suggestedAmount, this.source, this.groupName});

  String? get hint => switch (source) {
        'group' => 'سعر مجموعة ${groupName ?? ''}'.trim(),
        'last' => 'آخر سعر دفعه اللاعب',
        _ => null,
      };
}

final subscriptionDefaultsProvider = FutureProvider.autoDispose
    .family<SubscriptionDefaults, String>((ref, playerId) async {
  try {
    final res = await sl<ApiClient>().get<Map<String, dynamic>>(
      '/subscriptions/player/$playerId/defaults',
    );
    final d = (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
    return SubscriptionDefaults(
      suggestedAmount: (d['suggestedAmount'] as num?)?.toDouble(),
      source: d['source'] as String?,
      groupName: d['groupName'] as String?,
    );
  } catch (_) {
    // سيرفر قديم بلا المسار ⇒ لا اقتراح (الخانة فاضية زي الأول).
    return const SubscriptionDefaults();
  }
});

/// هل يقدر المستخدم الحالي يعطي خصم؟ (المدير دائماً، admin بصلاحية give_discounts)
bool canGiveDiscount(WidgetRef ref) {
  final user = ref.read(authStateProvider).valueOrNull?.user;
  if (user == null) return false;
  return user.isSuperAdmin || user.isAcademyAdmin || user.hasPermission('give_discounts');
}

String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

/// حالة السعر والخصم. [netController] = المطلوب بعد الخصم — يُمرَّر لقسم الدفع
/// (كامل/جزئي) ويُرسل كـ amount.
class SubscriptionPriceController {
  final priceController = TextEditingController();
  final discountController = TextEditingController();
  final reasonController = TextEditingController();
  final netController = TextEditingController();
  bool discountEnabled = false;

  SubscriptionPriceController() {
    priceController.addListener(recompute);
    discountController.addListener(recompute);
  }

  double get price => double.tryParse(priceController.text.trim()) ?? 0;

  double get discount =>
      discountEnabled ? (double.tryParse(discountController.text.trim()) ?? 0) : 0;

  double get net => (price - discount).clamp(0, double.infinity).toDouble();

  String? get reason {
    final r = reasonController.text.trim();
    return discountEnabled && r.isNotEmpty ? r : null;
  }

  void recompute() {
    final text = priceController.text.trim().isEmpty ? '' : _fmt(net);
    if (netController.text != text) netController.text = text;
  }

  void dispose() {
    priceController.dispose();
    discountController.dispose();
    reasonController.dispose();
    netController.dispose();
  }
}

/// خانة السعر (تتملي تلقائياً من سعر المجموعة/آخر سعر) + مفتاح الخصم.
class SubscriptionPriceSection extends ConsumerStatefulWidget {
  final SubscriptionPriceController controller;
  final String playerId;
  final String currencyLabel;

  const SubscriptionPriceSection({
    super.key,
    required this.controller,
    required this.playerId,
    required this.currencyLabel,
  });

  @override
  ConsumerState<SubscriptionPriceSection> createState() => _SubscriptionPriceSectionState();
}

class _SubscriptionPriceSectionState extends ConsumerState<SubscriptionPriceSection> {
  SubscriptionPriceController get c => widget.controller;
  String? _hint;
  bool _prefilled = false;

  InputDecoration _decoration({String? hint, Widget? prefixIcon, String? suffix, String? helper}) =>
      InputDecoration(
        hintText: hint,
        helperText: helper,
        prefixIcon: prefixIcon,
        suffixText: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // السعر المقترح يُكتب مرة واحدة فقط ولو الخانة فاضية (يفضل قابلاً للتعديل).
    ref.watch(subscriptionDefaultsProvider(widget.playerId)).whenData(_applyDefaults);
    final allowDiscount = canGiveDiscount(ref);
    final money = [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))];
    final label = theme.textTheme.labelLarge?.copyWith(
      color: AppColors.grey700,
      fontWeight: FontWeight.w600,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(AppStrings.subscriptionAmount, style: label),
        Gap(8.h),
        TextFormField(
          controller: c.priceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: money,
          decoration: _decoration(
            hint: 'مثال: 500',
            prefixIcon: const Icon(Icons.monetization_on_outlined),
            suffix: widget.currencyLabel,
            helper: _hint,
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) return AppStrings.required;
            final amount = double.tryParse(value.trim());
            if (amount == null || amount <= 0) return 'الرجاء إدخال مبلغ صحيح';
            return null;
          },
        ),
        if (allowDiscount) ...[
          Gap(4.h),
          SwitchListTile(
            title: const Text('خصم'),
            value: c.discountEnabled,
            contentPadding: EdgeInsets.zero,
            onChanged: (v) => setState(() {
              c.discountEnabled = v;
              c.recompute();
            }),
          ),
          if (c.discountEnabled) ...[
            TextFormField(
              controller: c.discountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: money,
              decoration: _decoration(
                hint: 'المبلغ المخصوم',
                prefixIcon: const Icon(Icons.discount_outlined),
                suffix: widget.currencyLabel,
              ),
              validator: (value) {
                if (!c.discountEnabled) return null;
                final d = double.tryParse(value?.trim() ?? '');
                if (d == null || d <= 0) return 'اكتب مبلغ الخصم';
                if (d > c.price + 0.005) return 'الخصم أكبر من السعر';
                return null;
              },
            ),
            Gap(8.h),
            TextFormField(
              controller: c.reasonController,
              maxLength: 100,
              decoration: _decoration(
                hint: 'سبب الخصم (اختياري) — مثال: إخوة',
                prefixIcon: const Icon(Icons.notes_outlined),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: c.netController,
              builder: (_, __, ___) => Text(
                'المطلوب بعد الخصم: ${c.netController.text.isEmpty ? '—' : c.netController.text} ${widget.currencyLabel}',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  void _applyDefaults(SubscriptionDefaults d) {
    if (_prefilled || !mounted) return;
    _prefilled = true;
    if (d.suggestedAmount == null) return;
    // قد نُستدعى أثناء build (fireImmediately) — نؤجّل تعديل النص والحالة لما بعد الإطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (c.priceController.text.trim().isEmpty) {
        c.priceController.text = _fmt(d.suggestedAmount!);
      }
      setState(() => _hint = d.hint);
    });
  }
}
