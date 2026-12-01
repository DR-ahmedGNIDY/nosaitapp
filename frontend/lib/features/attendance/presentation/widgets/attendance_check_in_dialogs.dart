import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/features/attendance/domain/entities/attendance_entity.dart';
import 'package:basketball_academy/features/attendance/presentation/widgets/subscription_stats_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart' show DateFormat;

/// حوارات التحضير المشتركة بين شاشة المسح وقائمة اللاعبين، حتى يتصرف
/// التحضير بنفس الطريقة من المكانين.

/// اشتراك اللاعب مجمّد: true = فك التجميد وتسجيل الحضور.
Future<bool> showUnfreezeDialog(BuildContext context, AttendanceRecordResult res) async {
  final until = res.frozenUntil == null
      ? ''
      : ' حتى ${DateFormat('dd/MM/yyyy', 'ar').format(res.frozenUntil!.subtract(const Duration(days: 1)))}';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('الاشتراك مجمّد'),
      content: Text(
        'اشتراك ${res.playerName} مجمّد$until.\n'
        'لو اللاعب رجع للتمرين، فك التجميد وسجّل حضوره — الأيام المتبقية من التجميد هترجع لاشتراكه.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('فك التجميد وتسجيل الحضور'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// اشتراك اللاعب منتهٍ: يرجّع 'renew' | AttendanceKind.payLater/makeup/free | 'cancel' | null.
Future<String?> showExpiredSubscriptionDialog(
    BuildContext context, AttendanceRecordResult res) {
  // تعويض الغياب متاح فقط لو يوجد اشتراك سابق فيه غياب فعلي.
  final stats = res.stats;
  final canMakeup = stats != null && stats.hasSubscription && stats.absent > 0;

  Widget option(
    BuildContext ctx, {
    required String value,
    required String label,
    required String hint,
    required IconData icon,
    required Color color,
    bool enabled = true,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: enabled ? color : AppColors.grey300),
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            alignment: AlignmentDirectional.centerStart,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
          ),
          onPressed: enabled ? () => Navigator.of(ctx).pop(value) : null,
          child: Row(
            children: [
              Icon(icon, size: 20.sp),
              Gap(10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700)),
                    Text(hint,
                        style: TextStyle(fontSize: 10.sp, color: AppColors.grey500)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16.r),
      ),
      title: const Text('اشتراك اللاعب منتهي'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('اشتراك اللاعب ${res.playerName} منتهي. ماذا تريد أن تفعل؟'),
            if (stats != null) ...[
              Gap(12.h),
              SubscriptionStatsBanner(stats: stats, compact: true),
            ],
            Gap(14.h),
            option(ctx,
                value: 'renew',
                label: 'تجديد',
                hint: 'فتح شاشة تجديد الاشتراك',
                icon: Icons.autorenew,
                color: AppColors.primary),
            option(ctx,
                value: AttendanceKind.payLater,
                label: 'حضور والدفع لاحقاً',
                hint: 'يُحتسب من حصص الاشتراك الجديد عند التجديد',
                icon: Icons.schedule,
                color: AppColors.warning),
            option(ctx,
                value: AttendanceKind.makeup,
                label: 'تعويض غياب سابق',
                hint: canMakeup
                    ? 'يُضاف كحضور للاشتراك السابق (يقلّ الغياب يوماً)'
                    : 'لا يوجد غياب في الاشتراك السابق لتعويضه',
                icon: Icons.event_repeat,
                color: AppColors.secondary,
                enabled: canMakeup),
            option(ctx,
                value: AttendanceKind.free,
                label: 'حصة مجانية',
                hint: 'يُسجَّل الحضور ولا يُحتسب في عدد حصص أي اشتراك',
                icon: Icons.card_giftcard,
                color: const Color(0xFF2D9748)),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => Navigator.of(ctx).pop('cancel'),
                child: const Text('إلغاء'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
