import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/network/api_client.dart';
import 'package:basketball_academy/features/attendance/domain/entities/attendance_entity.dart';
import 'package:basketball_academy/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:basketball_academy/features/attendance/domain/usecases/record_attendance_usecase.dart';
import 'package:basketball_academy/features/attendance/presentation/widgets/attendance_check_in_dialogs.dart';
import 'package:basketball_academy/features/subscription/presentation/screens/renew_subscription_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';

/// لاعب في قائمة التحضير (من GET /attendance/roster).
class RosterRow {
  final String id;
  final String fullName;
  final String playerCode;
  final String? imageUrl;
  final String? groupId;
  final String? groupName;
  final bool scheduledToday;
  final bool presentToday;
  final String? attendanceId;
  final String? attendanceTime;
  final String subscriptionState; // active | expired | frozen | none

  const RosterRow({
    required this.id,
    required this.fullName,
    required this.playerCode,
    this.imageUrl,
    this.groupId,
    this.groupName,
    this.scheduledToday = false,
    this.presentToday = false,
    this.attendanceId,
    this.attendanceTime,
    this.subscriptionState = 'none',
  });

  factory RosterRow.fromJson(Map<String, dynamic> j) => RosterRow(
        id: j['id']?.toString() ?? '',
        fullName: j['fullName']?.toString() ?? '',
        playerCode: j['playerCode']?.toString() ?? '',
        imageUrl: j['image_url'] as String?,
        groupId: j['groupId'] as String?,
        groupName: j['groupName'] as String?,
        scheduledToday: j['scheduledToday'] == true,
        presentToday: j['presentToday'] == true,
        attendanceId: j['attendanceId'] as String?,
        attendanceTime: j['attendanceTime'] as String?,
        subscriptionState: j['subscriptionState']?.toString() ?? 'none',
      );

  /// يطابق البحث بالاسم أو الكود (أ/إ/آ/ا و ة/ه و ى/ي متكافئة).
  bool matches(String q) {
    if (q.isEmpty) return true;
    final n = normalizeArabic(q);
    return normalizeArabic(fullName).contains(n) || playerCode.toLowerCase().contains(q.toLowerCase());
  }
}

String normalizeArabic(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp('[ىئ]'), 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll(RegExp('[ً-ْـ]'), '');

/// فلتر المجموعة: null = الكل، 'none' = بدون مجموعة، أو معرّف مجموعة.
List<RosterRow> filterRoster(
  List<RosterRow> rows, {
  String? groupId,
  bool scheduledOnly = false,
  String query = '',
}) {
  return rows.where((r) {
    if (groupId == 'none' && r.groupId != null) return false;
    if (groupId != null && groupId != 'none' && r.groupId != groupId) return false;
    if (scheduledOnly && !r.scheduledToday) return false;
    return r.matches(query.trim());
  }).toList();
}

/// "قائمة اللاعبين" من شاشة الحضور: تحضير من القائمة مع فلتر بالمجموعات.
class AttendanceRosterScreen extends StatefulWidget {
  final String academyId;
  const AttendanceRosterScreen({super.key, required this.academyId});

  @override
  State<AttendanceRosterScreen> createState() => _AttendanceRosterScreenState();
}

class _AttendanceRosterScreenState extends State<AttendanceRosterScreen> {
  List<RosterRow> _rows = const [];
  List<({String id, String name})> _groups = const [];
  String? _error;
  bool _loading = true;
  String? _groupId; // null = الكل
  // الافتراضي: اللي مواعيدهم النهارده فقط، مع زر "عرض الكل".
  bool _scheduledOnly = true;
  String _query = '';
  final Set<String> _busy = {};

  String _two(int n) => n.toString().padLeft(2, '0');
  String get _today {
    final d = DateTime.now();
    return '${d.year}-${_two(d.month)}-${_two(d.day)}';
  }

  String get _now {
    final d = DateTime.now();
    return '${_two(d.hour)}:${_two(d.minute)}';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final res = await sl<ApiClient>().get<Map<String, dynamic>>(
        '/attendance/roster',
        queryParameters: {'academyId': widget.academyId, 'date': _today},
      );
      final data = (res.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      final rows = (data['rows'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => RosterRow.fromJson(e.cast<String, dynamic>()))
          .toList();
      final groups = (data['groups'] as List? ?? const [])
          .whereType<Map>()
          .map((g) => (id: g['_id'].toString(), name: g['name'].toString()))
          .toList();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _groups = groups;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذّر تحميل قائمة اللاعبين';
        _loading = false;
      });
    }
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? AppColors.error : AppColors.success,
      behavior: SnackBarBehavior.floating,
    ));
  }

  /// نفس مسار المسح: اشتراك منتهٍ ⇒ خيارات، مجمّد ⇒ فك التجميد.
  Future<void> _checkIn(RosterRow row, {String? mode}) async {
    setState(() => _busy.add(row.id));
    final result = await sl<RecordAttendanceUsecase>()(RecordAttendanceParams(
      code: row.playerCode,
      localDate: _today,
      localTime: _now,
      mode: mode,
    ));
    if (!mounted) return;
    setState(() => _busy.remove(row.id));

    await result.fold(
      (failure) async => _toast(failure.message, error: true),
      (res) async {
        if (res.subscriptionExpired && mode != null) {
          _toast('تعذّر تسجيل هذا النوع من الحضور — السيرفر يحتاج تحديثاً', error: true);
          return;
        }
        if (res.subscriptionExpired) {
          final action = await showExpiredSubscriptionDialog(context, res);
          if (!mounted) return;
          switch (action) {
            case AttendanceKind.payLater:
            case AttendanceKind.makeup:
            case AttendanceKind.free:
              await _checkIn(row, mode: action);
              break;
            case 'renew':
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RenewSubscriptionScreen(
                  playerId: res.playerId ?? row.id,
                  academyId: widget.academyId,
                  playerName: res.playerName,
                ),
              ));
              await _load(silent: true);
              break;
          }
          return;
        }
        if (res.frozen && mode != 'unfreeze') {
          if (await showUnfreezeDialog(context, res) && mounted) {
            await _checkIn(row, mode: 'unfreeze');
          }
          return;
        }
        _toast(res.alreadyToday ? '${row.fullName} متسجّل حضوره النهارده بالفعل' : 'تم تحضير ${row.fullName}');
        // تحديث صامت لجلب معرّف السجل (لإلغاء التحضير) — طلب واحد خفيف.
        await _load(silent: true);
      },
    );
  }

  Future<void> _undo(RosterRow row) async {
    final id = row.attendanceId;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء التحضير'),
        content: Text('إلغاء تسجيل حضور ${row.fullName} النهارده؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: AppColors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إلغاء التحضير'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy.add(row.id));
    final result = await sl<AttendanceRepository>().deleteAttendance(id);
    if (!mounted) return;
    setState(() => _busy.remove(row.id));
    result.fold(
      (f) => _toast(f.message, error: true),
      (_) {
        _toast('تم إلغاء تحضير ${row.fullName}');
        _load(silent: true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = filterRoster(_rows, groupId: _groupId, scheduledOnly: _scheduledOnly, query: _query);
    final present = visible.where((r) => r.presentToday).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('قائمة اللاعبين'),
        centerTitle: true,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'تحديث', onPressed: _load),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 0),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'بحث بالاسم أو الكود',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: AppColors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r)),
              ),
            ),
          ),
          SizedBox(
            height: 48.h,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
              children: [
                _chip('الكل', _groupId == null, () => setState(() => _groupId = null)),
                for (final g in _groups)
                  _chip(g.name, _groupId == g.id, () => setState(() => _groupId = g.id)),
                _chip('بدون مجموعة', _groupId == 'none', () => setState(() => _groupId = 'none')),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'حضر $present من ${visible.length}',
                    style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.grey700),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _scheduledOnly = !_scheduledOnly),
                  icon: Icon(_scheduledOnly ? Icons.people_alt_outlined : Icons.today_outlined),
                  label: Text(_scheduledOnly ? 'عرض الكل' : 'مواعيدهم النهارده'),
                ),
              ],
            ),
          ),
          Expanded(child: _body(visible)),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: EdgeInsetsDirectional.only(end: 6.w),
        child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap()),
      );

  Widget _body(List<RosterRow> visible) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, style: const TextStyle(color: AppColors.error)),
          Gap(8.h),
          OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ]),
      );
    }
    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24.r),
          child: Text(
            _scheduledOnly
                ? 'مفيش لاعبين مواعيدهم النهارده هنا — اضغط "عرض الكل"'
                : 'لا يوجد لاعبون',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.grey500),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 24.h),
        itemCount: visible.length,
        separatorBuilder: (_, __) => Gap(6.h),
        itemBuilder: (_, i) => _tile(visible[i]),
      ),
    );
  }

  Widget _tile(RosterRow r) {
    final busy = _busy.contains(r.id);
    final (stateLabel, stateColor) = switch (r.subscriptionState) {
      'active' => ('نشط', AppColors.success),
      'frozen' => ('مجمّد', const Color(0xFF0E7490)),
      'expired' => ('منتهي', AppColors.error),
      _ => ('بدون اشتراك', AppColors.grey500),
    };
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.primaryContainer,
          backgroundImage: (r.imageUrl ?? '').isNotEmpty ? CachedNetworkImageProvider(r.imageUrl!) : null,
          child: (r.imageUrl ?? '').isEmpty ? const Icon(Icons.person, color: AppColors.primary) : null,
        ),
        title: Text(r.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          [r.playerCode, if ((r.groupName ?? '').isNotEmpty) r.groupName!, stateLabel].join(' • '),
          style: TextStyle(fontSize: 11.sp, color: stateColor),
        ),
        trailing: busy
            ? SizedBox(width: 24.w, height: 24.w, child: const CircularProgressIndicator(strokeWidth: 2))
            : r.presentToday
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('حاضر ${r.attendanceTime ?? ''}'.trim(),
                        style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w700)),
                    IconButton(
                      icon: const Icon(Icons.undo, color: AppColors.grey500),
                      tooltip: 'إلغاء التحضير',
                      onPressed: r.attendanceId == null ? null : () => _undo(r),
                    ),
                  ])
                : FilledButton.icon(
                    onPressed: () => _checkIn(r),
                    icon: const Icon(Icons.how_to_reg_outlined, size: 18),
                    label: const Text('تحضير'),
                  ),
      ),
    );
  }
}
