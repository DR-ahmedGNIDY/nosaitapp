import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/errors/exceptions.dart';
import 'package:basketball_academy/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

/// سلفة موظف/مدرب كما يرجعها GET /payroll/advances.
class SalaryAdvance {
  final String id;
  final String staffId;
  final String staffName;
  final double amount;
  final String date; // YYYY-MM-DD
  final String startMonth; // YYYY-MM
  final int installments;
  final String note;
  final double deductedPaid;
  final double scheduled;
  final double remaining;
  final double installment;
  final String status; // open | partial | settled

  const SalaryAdvance({
    required this.id,
    required this.staffId,
    required this.staffName,
    required this.amount,
    required this.date,
    required this.startMonth,
    required this.installments,
    this.note = '',
    this.deductedPaid = 0,
    this.scheduled = 0,
    this.remaining = 0,
    this.installment = 0,
    this.status = 'open',
  });

  static double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  factory SalaryAdvance.fromJson(Map<String, dynamic> j) => SalaryAdvance(
        id: j['_id']?.toString() ?? '',
        staffId: j['staffId']?.toString() ?? '',
        staffName: j['staffName']?.toString() ?? '',
        amount: _n(j['amount']),
        date: j['date']?.toString() ?? '',
        startMonth: j['startMonth']?.toString() ?? '',
        installments: (j['installments'] as num?)?.toInt() ?? 1,
        note: j['note']?.toString() ?? '',
        deductedPaid: _n(j['deductedPaid']),
        scheduled: _n(j['scheduled']),
        remaining: _n(j['remaining']),
        installment: _n(j['installment']),
        status: j['status']?.toString() ?? 'open',
      );

  bool get isSettled => status == 'settled';

  /// لا تُحذف لو اتخصم منها في راتب مدفوع.
  bool get canDelete => deductedPaid <= 0.005;

  String get statusLabel => switch (status) {
        'settled' => 'مسددة',
        'partial' => 'جاري الخصم',
        _ => 'لم تُخصم بعد',
      };
}

String _money(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

String _apiError(Object e) {
  // ApiClient يحوّل أخطاء Dio إلى AppException برسالة الخادم.
  if (e is AppException && e.message.isNotEmpty) return e.message;
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) return data['message'].toString();
  }
  return 'حدث خطأ، حاول مرة أخرى';
}

/// سلف الموظفين/المدربين: تُصرف الآن وتُخصم من الراتب مرة واحدة أو على أقساط.
class SalaryAdvancesScreen extends StatefulWidget {
  const SalaryAdvancesScreen({super.key});

  @override
  State<SalaryAdvancesScreen> createState() => _SalaryAdvancesScreenState();
}

class _SalaryAdvancesScreenState extends State<SalaryAdvancesScreen> {
  List<SalaryAdvance> _items = const [];
  bool _loading = true;
  String? _error;
  bool _showSettled = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await sl<ApiClient>().get<Map<String, dynamic>>('/payroll/advances');
      final list = (res.data?['data'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => SalaryAdvance.fromJson(e.cast<String, dynamic>()))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _apiError(e);
        _loading = false;
      });
    }
  }

  void _toast(String msg, {bool error = false}) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: error ? AppColors.error : AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );

  Future<void> _add() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddAdvanceSheet(),
    );
    if (saved == true) {
      _changed = true;
      _toast('تم تسجيل السلفة — ولو راتب الشهر متولّد اتحدّث خصمه');
      await _load();
    }
  }

  Future<void> _delete(SalaryAdvance a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف السلفة'),
        content: Text('حذف سلفة ${a.staffName} (${_money(a.amount)})؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: AppColors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await sl<ApiClient>().delete('/payroll/advances/${a.id}');
      _changed = true;
      _toast('تم حذف السلفة');
      await _load();
    } catch (e) {
      _toast(_apiError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items.where((a) => _showSettled || !a.isSettled).toList();
    final openTotal = _items.where((a) => !a.isSettled).fold<double>(0, (s, a) => s + a.amount - a.deductedPaid);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('سلف الموظفين'), centerTitle: true),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: const Text('سلفة جديدة'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, style: const TextStyle(color: AppColors.error)),
                      Gap(8.h),
                      OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                    ]),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 90.h),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'المتبقي على الموظفين: ${_money(openTotal)}',
                                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700),
                              ),
                            ),
                            FilterChip(
                              label: const Text('عرض المسددة'),
                              selected: _showSettled,
                              onSelected: (v) => setState(() => _showSettled = v),
                            ),
                          ],
                        ),
                        Gap(8.h),
                        if (visible.isEmpty)
                          Padding(
                            padding: EdgeInsets.only(top: 60.h),
                            child: const Center(
                              child: Text('لا توجد سلف', style: TextStyle(color: AppColors.grey500)),
                            ),
                          ),
                        for (final a in visible) _card(a),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _card(SalaryAdvance a) {
    final color = a.isSettled
        ? AppColors.success
        : (a.status == 'partial' ? AppColors.warning : AppColors.grey600);
    return Card(
      margin: EdgeInsets.only(bottom: 8.h),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
      child: Padding(
        padding: EdgeInsets.all(12.r),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(a.staffName, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.sp)),
                ),
                Text(a.statusLabel, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.sp)),
                if (a.canDelete)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.error),
                    tooltip: 'حذف',
                    onPressed: () => _delete(a),
                  ),
              ],
            ),
            Text('المبلغ: ${_money(a.amount)} • صُرفت يوم ${a.date}', style: TextStyle(fontSize: 12.sp)),
            Text(
              a.installments == 1
                  ? 'تُخصم مرة واحدة من راتب ${a.startMonth}'
                  : 'على ${a.installments} أقساط (${_money(a.installment)} شهرياً) بدءاً من ${a.startMonth}',
              style: TextStyle(fontSize: 12.sp, color: AppColors.grey600),
            ),
            Text(
              'اتخصم: ${_money(a.deductedPaid)}'
              '${a.scheduled > 0 ? ' • مجدول في رواتب معلّقة: ${_money(a.scheduled)}' : ''}'
              ' • المتبقي: ${_money(a.remaining)}',
              style: TextStyle(fontSize: 12.sp, color: color),
            ),
            if (a.note.isNotEmpty)
              Text(a.note, style: TextStyle(fontSize: 11.sp, color: AppColors.grey500)),
          ],
        ),
      ),
    );
  }
}

/// نموذج إضافة سلفة.
class _AddAdvanceSheet extends StatefulWidget {
  const _AddAdvanceSheet();

  @override
  State<_AddAdvanceSheet> createState() => _AddAdvanceSheetState();
}

class _AddAdvanceSheetState extends State<_AddAdvanceSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  List<({String id, String name})> _staff = const [];
  String? _staffId;
  DateTime _date = DateTime.now();
  int _installments = 1;
  bool _saving = false;
  bool _loadingStaff = true;

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadStaff() async {
    try {
      final res = await sl<ApiClient>().get<Map<String, dynamic>>('/staff', queryParameters: {'limit': 100});
      final list = (res.data?['data'] as List? ?? const [])
          .whereType<Map>()
          .map((s) => (id: s['_id'].toString(), name: s['fullName'].toString()))
          .toList();
      if (mounted) {
        setState(() {
          _staff = list;
          _loadingStaff = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingStaff = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await sl<ApiClient>().post('/payroll/advances', data: {
        'staffId': _staffId,
        'amount': double.parse(_amount.text.trim()),
        'date': DateFormat('yyyy-MM-dd').format(_date),
        'installments': _installments,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_apiError(e)), backgroundColor: AppColors.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    return Padding(
      padding: EdgeInsets.only(
        left: 16.w,
        right: 16.w,
        top: 16.h,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16.h,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('سلفة جديدة', style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w700)),
              Gap(12.h),
              if (_loadingStaff)
                const LinearProgressIndicator()
              else
                DropdownButtonFormField<String>(
                  initialValue: _staffId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الموظف / المدرب'),
                  items: [
                    for (final s in _staff) DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (v) => setState(() => _staffId = v),
                  validator: (v) => v == null ? 'اختر الموظف' : null,
                ),
              Gap(12.h),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
                decoration: const InputDecoration(labelText: 'مبلغ السلفة', prefixIcon: Icon(Icons.payments_outlined)),
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  return n == null || n <= 0 ? 'اكتب مبلغ صحيح' : null;
                },
              ),
              Gap(12.h),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: const Text('تاريخ الصرف'),
                subtitle: Text(DateFormat('dd/MM/yyyy', 'ar').format(_date)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(DateTime.now().year - 1),
                    lastDate: DateTime.now().add(const Duration(days: 31)),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
              DropdownButtonFormField<int>(
                initialValue: _installments,
                decoration: const InputDecoration(labelText: 'طريقة الخصم من الراتب'),
                items: [
                  const DropdownMenuItem(value: 1, child: Text('مرة واحدة (راتب الشهر)')),
                  for (var i = 2; i <= 12; i++) DropdownMenuItem(value: i, child: Text('على $i أقساط شهرية')),
                ],
                onChanged: (v) => setState(() => _installments = v ?? 1),
              ),
              if (_installments > 1 && amount > 0) ...[
                Gap(4.h),
                Text('القسط الشهري ≈ ${_money(amount / _installments)}',
                    style: const TextStyle(color: AppColors.grey600)),
              ],
              Gap(4.h),
              const Text(
                'لو صافي الراتب أقل من القسط، يتخصم المتاح والباقي يترحّل للشهر اللي بعده.',
                style: TextStyle(color: AppColors.grey500, fontSize: 12),
              ),
              Gap(8.h),
              TextFormField(
                controller: _note,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
              ),
              Gap(8.h),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('حفظ السلفة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
