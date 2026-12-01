import 'package:basketball_academy/core/ads/ad_banner_slot.dart';
import 'package:basketball_academy/core/ads/ads_interstitial_helper.dart';
import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/router/app_router.dart';
import 'package:basketball_academy/core/utils/currency_utils.dart';
import 'package:basketball_academy/features/player_portal/presentation/providers/player_data_providers.dart';
import 'package:basketball_academy/features/player_portal/presentation/providers/player_session_provider.dart';
import 'package:basketball_academy/features/player_portal/presentation/screens/player_matches_screen.dart';
import 'package:basketball_academy/features/player_portal/presentation/screens/player_receipts_screen.dart';
import 'package:basketball_academy/features/tournaments/presentation/screens/player_tournaments_screen.dart';
import 'package:basketball_academy/features/match_stats/player_match_stats_screen.dart';
import 'package:basketball_academy/features/player_portal/presentation/screens/player_training_rating_screen.dart';
import 'package:basketball_academy/features/player_portal/presentation/widgets/player_photo_sheet.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

/// لوحة اللاعب — تحية + تنبيه اشتراك + إحصائيات سريعة + إجراءات سريعة
/// (المتجر/الألبوم) + جدول التدريب (مع تمييز اليوم) + الحضور + التقييمات،
/// مع وصول سريع للمحادثة والإشعارات (بعدّادات غير المقروء).
class PlayerDashboardScreen extends ConsumerWidget {
  const PlayerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // تجهيز إعلان ملء الشاشة مسبقاً ليكون العرض التالي فورياً (لا يفعل شيئاً
    // إذا كانت السياسة تمنع الإعلانات).
    AdsInterstitial.preload(ref);

    final dashAsync = ref.watch(playerDashboardProvider);
    final data = dashAsync.valueOrNull;
    final unreadNotif =
        ((data?['notifications'] as Map?)?['unread'] as num?)?.toInt() ?? 0;
    final unreadChat = ((data?['chat'] as Map?)?['unread'] as num?)?.toInt() ?? 0;

    return Scaffold(
      // بانر إعلاني — يختفي تلقائياً للمشترك ولأي حالة غير معروفة.
      bottomNavigationBar: const AdBannerSlot(),
      appBar: AppBar(
        title: const Text('لوحة اللاعب'),
        actions: [
          Badge.count(
            count: unreadNotif,
            isLabelVisible: unreadNotif > 0,
            child: IconButton(
              tooltip: 'الإشعارات',
              icon: const Icon(Icons.notifications_outlined),
              onPressed: () async {
                await AdsInterstitial.maybeShow(ref);
                if (context.mounted) context.push(AppRoutes.playerNotifications);
              },
            ),
          ),
          Badge.count(
            count: unreadChat,
            isLabelVisible: unreadChat > 0,
            child: IconButton(
              tooltip: 'المحادثة',
              icon: const Icon(Icons.chat_outlined),
              onPressed: () => context.push(AppRoutes.playerChat),
            ),
          ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(playerSessionProvider.notifier).logout();
              if (context.mounted) context.go(AppRoutes.welcome);
            },
          ),
        ],
      ),
      body: dashAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.error, size: 48),
              Gap(12.h),
              const Text('تعذّر تحميل البيانات'),
              Gap(12.h),
              ElevatedButton(
                onPressed: () => ref.invalidate(playerDashboardProvider),
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
        data: (data) {
          final sub = data['subscription'] as Map<String, dynamic>?;
          final attendance = data['attendance'] as Map<String, dynamic>?;
          final latestEval = data['latestEvaluation'] as Map<String, dynamic>?;
          final evals = (data['evaluations'] as List<dynamic>?) ?? const [];
          final alert = _subscriptionAlert(context, sub);
          final debtAlert = _debtAlert(
            context,
            data['balance'] as Map<String, dynamic>?,
            data['academy'] as Map<String, dynamic>?,
          );

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(playerDashboardProvider),
            child: ListView(
              padding: EdgeInsets.all(16.r),
              children: [
                _header(context, ref, data['player'] as Map<String, dynamic>?),
                Gap(16.h),
                _socialLinksCard(context, ref),
                if (alert != null) ...[alert, Gap(16.h)],
                if (debtAlert != null) ...[debtAlert, Gap(16.h)],
                _statsRow(sub, attendance, latestEval),
                if (_discountNote(sub) != null) ...[
                  Gap(8.h),
                  _discountNote(sub)!,
                ],
                Gap(16.h),
                _quickActions(context, ref),
                Gap(16.h),
                _scheduleCard(data['schedule'] as Map<String, dynamic>?),
                Gap(16.h),
                _attendanceCard(attendance),
                Gap(16.h),
                _evaluationCard(evals, latestEval),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── روابط التواصل الاجتماعي للأكاديمية (تظهر فقط إن كانت مضبوطة) ──
  Widget _socialLinksCard(BuildContext context, WidgetRef ref) {
    // ⚠️ كانت هذه البطاقة تجلب الأكاديمية من GET /academies/:id — وهو مسار
    // محمي بـ protect (مدراء فقط)، فيردّ 401 لتوكن اللاعب. و_AuthInterceptor
    // كان يمسح التوكن عند أي 401، فتسقط جلسة اللاعب صامتةً ويفشل كل ما بعدها
    // (المتجر، الألبوم…) برسالة "يجب تسجيل الدخول". الروابط الآن تصل ضمن
    // حمولة /player/dashboard نفسها، فلا نداء لمسار المدير إطلاقاً.
    final academy =
        ref.watch(playerDashboardProvider).valueOrNull?['academy'] as Map?;
    if (academy == null) return const SizedBox.shrink();

    String v(String k) => (academy[k] as String?) ?? '';

    final links = <(IconData, String)>[
      if (v('websiteUrl').isNotEmpty) (Icons.language, v('websiteUrl')),
      if (v('facebookUrl').isNotEmpty) (Icons.facebook, v('facebookUrl')),
      if (v('tiktokUrl').isNotEmpty) (Icons.music_note, v('tiktokUrl')),
      if (v('instagramUrl').isNotEmpty)
        (Icons.camera_alt_outlined, v('instagramUrl')),
    ];
    if (links.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: AppColors.grey100,
            borderRadius: BorderRadius.circular(14.r),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final link in links)
                IconButton(
                  onPressed: () => _openSocialLink(context, link.$2),
                  icon: Icon(link.$1, color: AppColors.secondary),
                ),
            ],
          ),
        ),
        Gap(16.h),
      ],
    );
  }

  Future<void> _openSocialLink(BuildContext context, String url) async {
    var target = url.trim();
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      target = 'https://$target';
    }
    final uri = Uri.tryParse(target);
    if (uri == null) return;
    bool ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح الرابط')),
      );
    }
  }

  // ── تحية حسب الوقت ──
  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير';
    if (h < 18) return 'مساء الخير';
    return 'مساء الخير';
  }

  Widget _header(BuildContext context, WidgetRef ref, Map<String, dynamic>? p) {
    final name = p?['fullName'] as String? ?? '';
    final code = p?['playerCode'] as String? ?? '';
    final imageUrl = p?['image_url'] as String?;
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    return Container(
      padding: EdgeInsets.all(18.r),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.secondary, AppColors.secondaryLight],
        ),
        borderRadius: BorderRadius.circular(18.r),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: () => showPlayerPhotoSheet(context, ref, hasImage: hasImage),
            customBorder: const CircleBorder(),
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 28.r,
                  backgroundColor: AppColors.white,
                  backgroundImage:
                      hasImage ? CachedNetworkImageProvider(imageUrl) : null,
                  child: hasImage
                      ? null
                      : Icon(Icons.person, color: AppColors.secondary, size: 30.sp),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: EdgeInsets.all(3.r),
                    decoration: const BoxDecoration(
                      color: AppColors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.edit,
                        size: 11.sp, color: AppColors.secondary),
                  ),
                ),
              ],
            ),
          ),
          Gap(14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_greeting()} 👋',
                    style: TextStyle(
                        color: AppColors.white.withValues(alpha: 0.85),
                        fontSize: 12.sp)),
                Gap(2.h),
                Text(name,
                    style: TextStyle(
                        color: AppColors.white,
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w800)),
                Gap(4.h),
                Text(code,
                    style: TextStyle(
                        color: AppColors.white.withValues(alpha: 0.8), fontSize: 13.sp)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── بانر تنبيه الاشتراك — يظهر فقط عند غياب اشتراك/انتهائه/قربه ──
  Widget? _subscriptionAlert(BuildContext context, Map<String, dynamic>? sub) {
    if (sub == null) {
      return _alertBanner(
        context,
        color: AppColors.warning,
        bg: AppColors.warningLight,
        icon: Icons.info_outline,
        title: 'لا يوجد اشتراك مسجّل',
        message: 'تواصل مع الأكاديمية لتفعيل اشتراكك.',
      );
    }
    final active = sub['isActive'] == true;
    final days = (sub['daysRemaining'] as num?)?.toInt() ?? 0;
    // التجميد: اشتراك مجمّد الآن ⇒ تنبيه التجميد بدل "يقارب الانتهاء".
    if (active && sub['freezeStatus'] == 'frozen') {
      final freeze = sub['currentFreeze'] as Map?;
      final end = DateTime.tryParse((freeze?['endDate'] ?? '').toString())?.toLocal();
      final last = end?.subtract(const Duration(days: 1));
      final lastStr = last == null
          ? ''
          : ' حتى ${last.day.toString().padLeft(2, '0')}/${last.month.toString().padLeft(2, '0')}/${last.year}';
      return _alertBanner(
        context,
        color: const Color(0xFF0E7490),
        bg: const Color(0xFFE0F2F7),
        icon: Icons.ac_unit,
        title: 'اشتراكك مجمّد$lastStr',
        message: 'أيام التجميد مش بتتحسب غياب، ومدة اشتراكك اتمدت بنفس الأيام.',
      );
    }
    if (!active) {
      return _alertBanner(
        context,
        color: AppColors.error,
        bg: AppColors.errorLight,
        icon: Icons.error_outline,
        title: 'اشتراكك منتهٍ',
        message: 'جدّد اشتراكك لمواصلة التدريبات.',
      );
    }
    if (days <= 7) {
      return _alertBanner(
        context,
        color: AppColors.warning,
        bg: AppColors.warningLight,
        icon: Icons.access_time,
        title: 'اشتراكك يقارب الانتهاء',
        message: 'باقٍ $days ${days == 1 ? 'يوم' : 'أيام'} على انتهاء الاشتراك.',
      );
    }
    return null;
  }

  // ── بانر المبلغ المتبقي (الدفع الجزئي) — يظهر فقط لو فيه مديونية ──
  Widget? _debtAlert(
    BuildContext context,
    Map<String, dynamic>? balance,
    Map<String, dynamic>? academy,
  ) {
    final due = (balance?['totalDue'] as num?)?.toDouble() ?? 0;
    if (due <= 0) return null;
    final currency =
        CurrencyUtils.label((academy?['currency'] as String?) ?? CurrencyUtils.defaultCode);
    final amount = due == due.roundToDouble()
        ? due.toStringAsFixed(0)
        : due.toStringAsFixed(2);
    return _alertBanner(
      context,
      color: AppColors.warning,
      bg: AppColors.warningLight,
      icon: Icons.account_balance_wallet_outlined,
      title: 'عليك مبلغ متبقٍ',
      message: 'المتبقي من اشتراكك: $amount $currency. تواصل مع الأكاديمية للسداد.',
    );
  }

  Widget _alertBanner(
    BuildContext context, {
    required Color color,
    required Color bg,
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Container(
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 26.sp),
          Gap(12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: color,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w800)),
                Gap(2.h),
                Text(message,
                    style: TextStyle(fontSize: 12.sp, color: AppColors.grey700)),
              ],
            ),
          ),
          Gap(8.w),
          TextButton(
            onPressed: () => context.push(AppRoutes.playerChat),
            style: TextButton.styleFrom(foregroundColor: color),
            child: const Text('تواصل'),
          ),
        ],
      ),
    );
  }

  // ── خصم الاشتراك الحالي (لو موجود) ──
  Widget? _discountNote(Map<String, dynamic>? sub) {
    final d = (sub?['discountAmount'] as num?)?.toDouble() ?? 0;
    if (d <= 0) return null;
    final base = (sub?['baseAmount'] as num?)?.toDouble();
    String f(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
    return Row(
      children: [
        const Icon(Icons.discount_outlined, size: 18, color: AppColors.success),
        Gap(6.w),
        Expanded(
          child: Text(
            base == null
                ? 'اشتراكك عليه خصم ${f(d)}'
                : 'اشتراكك عليه خصم ${f(d)} من ${f(base)}',
            style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  // ── صف الإحصائيات السريعة ──
  Widget _statsRow(
    Map<String, dynamic>? sub,
    Map<String, dynamic>? att,
    Map<String, dynamic>? ev,
  ) {
    final active = sub?['isActive'] == true;
    final days = (sub?['daysRemaining'] as num?)?.toInt();
    final count = (att?['presentCount'] as num?)?.toInt() ?? 0;
    final avg = ev?['average'];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _statTile(
              icon: Icons.event_available_outlined,
              value: days?.toString() ?? '—',
              label: 'يوم متبقٍ',
              color: sub == null
                  ? AppColors.grey500
                  : (!active || (days ?? 0) <= 7
                      ? AppColors.error
                      : AppColors.success),
            ),
          ),
          Gap(10.w),
          Expanded(
            child: _statTile(
              icon: Icons.how_to_reg_outlined,
              value: '$count',
              label: 'مرة حضور',
              color: AppColors.primary,
            ),
          ),
          Gap(10.w),
          Expanded(
            child: _statTile(
              icon: Icons.star_outline,
              value: avg != null ? '$avg' : '—',
              label: 'متوسط التقييم',
              color: AppColors.secondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statTile({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 14.r, horizontal: 8.r),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColors.grey200),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22.sp),
          Gap(8.h),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 20.sp, fontWeight: FontWeight.w900, color: color)),
          Gap(2.h),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.sp, color: AppColors.grey600)),
        ],
      ),
    );
  }

  // ── الإجراءات السريعة — مربّعان: المتجر والألبوم ──
  Widget _quickActions(BuildContext context, WidgetRef ref) {
    // "تقييم التمرين" يظهر يوم التمرين فقط وما دام لم يُقيَّم بعد.
    final pending = ref.watch(playerPendingTrainingRatingsProvider).valueOrNull ?? const [];
    final todayTraining = pending.where((p) => p['isToday'] == true).firstOrNull;
    final upcomingMatches =
        (ref.watch(playerMatchesProvider).valueOrNull?['upcomingCount'] as num?)?.toInt() ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(right: 4.r, bottom: 10.h),
          child: Text('الإجراءات السريعة',
              style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700)),
        ),
        if (todayTraining != null) ...[
          _actionTile(
            icon: Icons.star_rate_rounded,
            title: 'تقييم التمرين',
            subtitle: 'قيّم تمرين اليوم بالنجوم وشاركنا ملاحظاتك',
            colors: const [AppColors.warning, AppColors.primaryLight],
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => PlayerTrainingRatingScreen(
                attendanceId: todayTraining['attendanceId'] as String,
                date: todayTraining['date'] as String?,
              ),
            )),
          ),
          Gap(12.h),
        ],
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _actionTile(
                  icon: Icons.storefront_outlined,
                  title: 'متجر الأكاديمية',
                  subtitle: 'تصفّح المنتجات واطلب عبر واتساب',
                  colors: const [AppColors.primary, AppColors.primaryLight],
                  onTap: () async {
                    await AdsInterstitial.maybeShow(ref);
                    if (context.mounted) context.push(AppRoutes.playerStore);
                  },
                ),
              ),
              Gap(12.w),
              Expanded(
                child: _actionTile(
                  icon: Icons.photo_library_outlined,
                  title: 'ألبوم الأكاديمية',
                  subtitle: 'شاهد صور الأكاديمية وشاركها',
                  colors: const [AppColors.secondary, AppColors.secondaryLight],
                  onTap: () async {
                    await AdsInterstitial.maybeShow(ref);
                    if (context.mounted) context.push(AppRoutes.playerAlbum);
                  },
                ),
              ),
            ],
          ),
        ),
        Gap(12.h),
        // المباريات — رقم أحمر بعدد المباريات القادمة المسجّل فيها اللاعب.
        Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              width: double.infinity,
              child: _actionTile(
                icon: Icons.sports_basketball,
              title: 'المباريات',
              subtitle: upcomingMatches > 0
                  ? 'لديك مباريات قادمة — اعرض التفاصيل'
                  : 'مبارياتك القادمة والسابقة',
              colors: const [AppColors.secondaryDark, AppColors.secondary],
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const PlayerMatchesScreen(),
                )),
              ),
            ),
            if (upcomingMatches > 0)
              PositionedDirectional(
                top: -6,
                end: -6,
                child: Container(
                  constraints: BoxConstraints(minWidth: 24.r, minHeight: 24.r),
                  padding: EdgeInsets.symmetric(horizontal: 6.r),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    borderRadius: BorderRadius.circular(12.r),
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                  child: Text(
                    upcomingMatches > 99 ? '99+' : '$upcomingMatches',
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Gap(12.h),
        SizedBox(
          width: double.infinity,
          child: _actionTile(
            icon: Icons.emoji_events_outlined,
            title: 'البطولات',
            subtitle: 'جدول بطولات الأكاديمية ونتائج مبارياتك',
            colors: const [AppColors.warning, AppColors.primary],
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const PlayerTournamentsScreen(),
            )),
          ),
        ),
        Gap(12.h),
        SizedBox(
          width: double.infinity,
          child: _actionTile(
            icon: Icons.receipt_long_outlined,
            title: 'إيصالاتي',
            subtitle: 'إيصالات دفع اشتراكاتك — مشاركة وطباعة',
            colors: const [AppColors.success, AppColors.secondary],
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const PlayerReceiptsScreen(),
            )),
          ),
        ),
        Gap(12.h),
        SizedBox(
          width: double.infinity,
          child: _actionTile(
            icon: Icons.query_stats,
            title: 'إحصائياتي',
            subtitle: 'أرقامك في المباريات وترتيبك في الأكاديمية',
            colors: const [AppColors.primaryDark, AppColors.primary],
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const PlayerMatchStatsScreen(),
            )),
          ),
        ),
      ],
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.r),
      child: Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: EdgeInsets.all(10.r),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Icon(icon, color: AppColors.white, size: 26.sp),
            ),
            Gap(12.h),
            Text(title,
                style: TextStyle(
                    color: AppColors.white,
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800)),
            Gap(4.h),
            Text(subtitle,
                style: TextStyle(
                    color: AppColors.white.withValues(alpha: 0.9),
                    fontSize: 11.5.sp,
                    height: 1.3)),
          ],
        ),
      ),
    );
  }

  Widget _card({required String title, required IconData icon, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.grey200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 22.sp),
              Gap(8.w),
              Text(title, style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700)),
            ],
          ),
          Gap(12.h),
          child,
        ],
      ),
    );
  }

  Widget _emptyHint(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18.sp, color: AppColors.grey400),
        Gap(8.w),
        Text(text, style: TextStyle(fontSize: 13.sp, color: AppColors.grey500)),
      ],
    );
  }

  // ── اليوم بالعربية لمطابقة أيام الجدول ──
  String _arabicToday() {
    const names = {
      DateTime.saturday: 'السبت',
      DateTime.sunday: 'الأحد',
      DateTime.monday: 'الإثنين',
      DateTime.tuesday: 'الثلاثاء',
      DateTime.wednesday: 'الأربعاء',
      DateTime.thursday: 'الخميس',
      DateTime.friday: 'الجمعة',
    };
    return names[DateTime.now().weekday] ?? '';
  }

  Widget _scheduleCard(Map<String, dynamic>? schedule) {
    final days = (schedule?['attendanceDays'] as List<dynamic>?)?.cast<String>() ?? [];
    final times = (schedule?['trainingTimes'] as Map?)?.cast<String, dynamic>() ?? const {};
    String label(String d) {
      final t = times[d]?.toString();
      if (t == null || t.isEmpty) return d;
      final parts = t.split(':');
      final h = int.tryParse(parts[0]) ?? 0;
      final m = parts.length > 1 ? parts[1] : '00';
      final h12 = h % 12 == 0 ? 12 : h % 12;
      return '$d • $h12:$m ${h < 12 ? 'ص' : 'م'}';
    }
    final today = _arabicToday();
    return _card(
      title: 'جدول التدريب',
      icon: Icons.calendar_month_outlined,
      child: days.isEmpty
          ? _emptyHint(Icons.event_busy_outlined, 'لم يتم تحديد أيام تدريب')
          : Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: days.map((d) {
                final isToday = d == today;
                return Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.r, vertical: 7.r),
                  decoration: BoxDecoration(
                    color: isToday ? AppColors.primary : AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isToday) ...[
                        Icon(Icons.today, size: 14.sp, color: AppColors.white),
                        Gap(4.w),
                      ],
                      Text(
                        isToday ? '${label(d)} • اليوم' : label(d),
                        style: TextStyle(
                          fontSize: 12.5.sp,
                          fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                          color: isToday ? AppColors.white : AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _attendanceCard(Map<String, dynamic>? att) {
    final count = (att?['presentCount'] as num?)?.toInt() ?? 0;
    final recent = (att?['recent'] as List<dynamic>?) ?? const [];
    return _card(
      title: 'الحضور',
      icon: Icons.how_to_reg_outlined,
      child: recent.isEmpty
          ? _emptyHint(Icons.event_busy_outlined, 'لا يوجد حضور مسجّل بعد')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('إجمالي مرات الحضور المسجّلة: $count',
                    style: TextStyle(fontSize: 14.sp)),
                Gap(4.h),
                Text('آخر حضور: ${(recent.first as Map)['date'] ?? '—'}',
                    style: TextStyle(
                        fontSize: 12.sp,
                        color: AppColors.grey600,
                        fontWeight: FontWeight.w600)),
                Gap(12.h),
                Wrap(
                  spacing: 8.w,
                  runSpacing: 8.h,
                  children: recent.take(6).map((r) {
                    final m = r as Map;
                    return Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.r, vertical: 6.r),
                      decoration: BoxDecoration(
                        color: AppColors.successLight,
                        borderRadius: BorderRadius.circular(16.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                              m['kind'] == 'match'
                                  ? Icons.sports_basketball
                                  : Icons.check_circle,
                              size: 13.sp,
                              color: m['kind'] == 'match'
                                  ? AppColors.primary
                                  : AppColors.success),
                          Gap(5.w),
                          Text(m['kind'] == 'match' ? '${m['date'] ?? ''} • مباراة' : '${m['date'] ?? ''}',
                              style: TextStyle(
                                  fontSize: 11.sp,
                                  color: AppColors.grey700)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
    );
  }

  Widget _evaluationCard(List<dynamic> evals, Map<String, dynamic>? latest) {
    if (evals.isEmpty) {
      return _card(
        title: 'التقييمات',
        icon: Icons.star_outline,
        child: _emptyHint(Icons.star_border, 'لا يوجد تقييم بعد'),
      );
    }
    // ترتيب زمني تصاعدي لعرض التطوّر (الخادم يرجّعها تنازلياً).
    final points = evals.reversed
        .map((e) => ((e as Map)['average'] as num?)?.toDouble() ?? 0)
        .toList();
    final show = points.length > 6 ? points.sublist(points.length - 6) : points;
    final avg = latest?['average'];
    return _card(
      title: 'التقييمات',
      icon: Icons.star_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${avg ?? '—'}',
                  style: TextStyle(
                      fontSize: 24.sp,
                      fontWeight: FontWeight.w900,
                      color: AppColors.secondary)),
              Gap(4.w),
              Padding(
                padding: EdgeInsets.only(bottom: 4.h),
                child: Text('/ 10 — آخر تقييم',
                    style: TextStyle(fontSize: 12.sp, color: AppColors.grey600)),
              ),
            ],
          ),
          Gap(14.h),
          SizedBox(
            height: 70.h,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: show.map((v) {
                final ratio = (v / 10).clamp(0.05, 1.0);
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4.w),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(v.toStringAsFixed(1),
                            style: TextStyle(
                                fontSize: 9.sp,
                                color: AppColors.grey600,
                                fontWeight: FontWeight.w600)),
                        Gap(3.h),
                        Container(
                          height: 46.h * ratio,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.vertical(
                                top: Radius.circular(4.r)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Gap(16.h),
          const Divider(height: 1),
          Gap(12.h),
          _evaluationDetails(evals.first as Map),
        ],
      ),
    );
  }

  // تفاصيل آخر تقييم: درجة كل عنصر من 10 + ملاحظات المدرب.
  Widget _evaluationDetails(Map e) {
    double v(String k) => (e[k] as num?)?.toDouble() ?? 0;
    // بنود التقييم باسمها (مخصّصة لكل أكاديمية)؛ سيرفر قديم ⇒ الخمسة الثابتة.
    final scores = e['scores'];
    final items = scores is List && scores.isNotEmpty
        ? <(String, double)>[
            for (final s in scores.whereType<Map>())
              (s['label']?.toString() ?? '', (s['value'] as num?)?.toDouble() ?? 0),
          ]
        : <(String, double)>[
            ('اللياقة', v('fitness')),
            ('المهارات الأساسية', v('basicSkills')),
            ('الهجوم', v('attack')),
            ('الدفاع', v('defense')),
            ('الالتزام', v('commitment')),
          ];
    final notes = (e['notes'] as String?)?.trim() ?? '';
    final date = DateTime.tryParse(e['evaluationDate']?.toString() ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          date == null
              ? 'تفاصيل آخر تقييم'
              : 'تفاصيل آخر تقييم (${date.day}/${date.month}/${date.year})',
          style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w800),
        ),
        Gap(10.h),
        for (final (label, score) in items)
          Padding(
            padding: EdgeInsets.only(bottom: 8.h),
            child: Row(
              children: [
                SizedBox(
                  width: 110.w,
                  child: Text(label,
                      style: TextStyle(fontSize: 12.5.sp, color: AppColors.grey700)),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6.r),
                    child: LinearProgressIndicator(
                      value: (score / 10).clamp(0.0, 1.0),
                      minHeight: 8.h,
                      backgroundColor: AppColors.grey100,
                      color: score >= 8
                          ? AppColors.success
                          : score >= 6
                              ? AppColors.primary
                              : AppColors.warning,
                    ),
                  ),
                ),
                Gap(8.w),
                SizedBox(
                  width: 34.w,
                  child: Text(score.toStringAsFixed(1),
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: 12.5.sp, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        if (notes.isNotEmpty) ...[
          Gap(4.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(10.r),
            decoration: BoxDecoration(
              color: AppColors.grey50,
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Text('ملاحظات المدرب: $notes',
                style: TextStyle(fontSize: 12.5.sp, color: AppColors.grey700, height: 1.5)),
          ),
        ],
      ],
    );
  }
}
