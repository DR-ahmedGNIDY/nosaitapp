import 'dart:async';

import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/errors/exceptions.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_records.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_subscription_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

final _ymd = DateFormat('yyyy-MM-dd', 'en');

/// سجل اشتراكات كل الأكاديميات: سطر لكل تفعيل أو تجديد.
class SubscriptionRecordsTab extends StatefulWidget {
  const SubscriptionRecordsTab({super.key});

  @override
  State<SubscriptionRecordsTab> createState() => _SubscriptionRecordsTabState();
}

class _SubscriptionRecordsTabState extends State<SubscriptionRecordsTab> {
  static const _states = {null: 'الكل', 'paid': 'مدفوع', 'unpaid': 'غير مدفوع', 'voided': 'ملغي'};

  final _search = TextEditingController();
  Timer? _debounce;
  String? _state;
  DateTimeRange? _range;
  List<PlatformRecord> _rows = [];
  int _total = 0;
  int _page = 1;
  int _request = 0; // يتجاهل رداً قديماً وصل بعد تغيير الفلتر
  bool _loading = true;
  String? _error;

  PlatformSubscriptionService get _service => sl<PlatformSubscriptionService>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    final page = more ? _page + 1 : 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _service.records(
        search: _search.text.trim(),
        state: _state,
        from: _range == null ? null : _ymd.format(_range!.start),
        to: _range == null ? null : _ymd.format(_range!.end),
        page: page,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _rows = more ? [..._rows, ...r.rows] : r.rows;
        _total = r.total;
        _page = page;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e is AppException ? e.message : 'حدث خطأ';
        _loading = false;
      });
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _range,
      locale: const Locale('ar'),
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    _load();
  }

  Future<void> _update(PlatformRecord r, Map<String, dynamic> data, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _service.updateRecord(r.id, data);
      messenger.showSnackBar(SnackBar(content: Text(done), backgroundColor: AppColors.success));
      if (mounted) await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e is AppException ? e.message : 'حدث خطأ'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  Future<void> _editPayment(PlatformRecord r) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => RecordPaymentDialog(record: r),
    );
    if (data != null && mounted) await _update(r, data, 'تم حفظ الدفع');
  }

  Future<void> _void(PlatformRecord r) async {
    final ok = r.voided ||
        await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('إلغاء السطر'),
                content: Text('سطر "${r.academyName}" هيخرج من الإيرادات. '
                    'اشتراك الأكاديمية نفسه مش هيتغير، وتقدر ترجّع السطر بعدين.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('رجوع')),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true), child: const Text('إلغاء السطر')),
                ],
              ),
            ) ==
            true;
    if (ok && mounted) {
      await _update(r, {'voided': !r.voided}, r.voided ? 'رجع السطر للسجل' : 'تم إلغاء السطر');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: TextField(
          controller: _search,
          decoration: const InputDecoration(
            hintText: 'ابحث باسم الأكاديمية',
            prefixIcon: Icon(Icons.search),
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 400), _load);
          },
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          for (final s in _states.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(s.value),
                selected: _state == s.key,
                onSelected: (_) {
                  setState(() => _state = s.key);
                  _load();
                },
              ),
            ),
          InputChip(
            avatar: const Icon(Icons.date_range, size: 18),
            label: Text(_range == null
                ? 'كل التواريخ'
                : 'من ${_ymd.format(_range!.start)} إلى ${_ymd.format(_range!.end)}'),
            onPressed: _pickRange,
            onDeleted: _range == null
                ? null
                : () {
                    setState(() => _range = null);
                    _load();
                  },
          ),
        ]),
      ),
      Expanded(child: _list()),
    ]);
  }

  Widget _list() {
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ]),
      );
    }
    if (_loading && _rows.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_rows.isEmpty) return const Center(child: Text('لا توجد اشتراكات مسجّلة'));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        itemCount: _rows.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          if (i < _rows.length) {
            return SubscriptionRecordCard(
              record: _rows[i],
              onPayment: () => _editPayment(_rows[i]),
              onVoid: () => _void(_rows[i]),
            );
          }
          if (_loading) return const Center(child: CircularProgressIndicator());
          if (_rows.length >= _total) {
            return Center(
                child: Text('$_total سطر', style: const TextStyle(color: AppColors.grey500)));
          }
          return OutlinedButton(
            onPressed: () => _load(more: true),
            child: Text('عرض المزيد (${_rows.length} من $_total)'),
          );
        },
      ),
    );
  }
}

class SubscriptionRecordCard extends StatelessWidget {
  final PlatformRecord record;
  final VoidCallback onPayment;
  final VoidCallback onVoid;

  const SubscriptionRecordCard({
    super.key,
    required this.record,
    required this.onPayment,
    required this.onVoid,
  });

  @override
  Widget build(BuildContext context) {
    final r = record;
    final (label, color) = r.voided
        ? ('ملغي', AppColors.grey500)
        : r.paid
            ? ('مدفوع', AppColors.success)
            : ('غير مدفوع', AppColors.warning);
    String d(DateTime? v) => v == null ? '-' : _ymd.format(v.toLocal());
    const small = TextStyle(fontSize: 12, color: AppColors.grey600);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.grey200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(r.academyName,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(label,
                style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          r.amount == null ? 'المبلغ غير محدد' : platformMoney(r.amount!, r.currency),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: r.amount == null ? AppColors.grey500 : AppColors.grey900,
            decoration: r.voided ? TextDecoration.lineThrough : null,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            r.isRenewal ? 'تجديد' : 'اشتراك جديد',
            platformPackageLabel(r.packageSize, r.maxPlayers),
            if (r.durationMonths != null) '${r.durationMonths} شهر',
            if (r.portalIncluded) 'حسابات اللاعبين',
          ].join(' • '),
          style: const TextStyle(fontSize: 13, color: AppColors.grey700),
        ),
        Text('من ${d(r.startDate)} إلى ${d(r.endDate)}', style: small),
        Text(
          [
            'اتسجّل ${r.date}',
            if (r.createdByName.isNotEmpty) r.createdByName,
            if (r.paid && r.paidOn != null) 'اتدفع ${r.paidOn}',
            if (r.isOld) 'من السجل القديم',
          ].join(' • '),
          style: small,
        ),
        if (r.note.isNotEmpty) Text(r.note, style: small),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          if (!r.voided)
            OutlinedButton.icon(
              onPressed: onPayment,
              icon: Icon(r.paid ? Icons.edit_outlined : Icons.payments_outlined, size: 18),
              label: Text(r.paid ? 'تعديل الدفع' : 'تسجيل كمدفوع'),
            ),
          TextButton(onPressed: onVoid, child: Text(r.voided ? 'رجّع السطر' : 'إلغاء السطر')),
        ]),
      ]),
    );
  }
}

/// مبلغ وتاريخ دفع سطر. يُرجع بيانات الـ PATCH أو null عند الإلغاء.
class RecordPaymentDialog extends StatefulWidget {
  final PlatformRecord record;
  const RecordPaymentDialog({super.key, required this.record});

  @override
  State<RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<RecordPaymentDialog> {
  bool _paid = true;
  late DateTime? _date = DateTime.tryParse(widget.record.paidOn ?? '');
  late final _amount = TextEditingController(
    text: widget.record.amount != null
        ? NumberFormat('0.##', 'en').format(widget.record.amount)
        : '${widget.record.suggestedPrice ?? ''}',
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final amount = double.tryParse(_amount.text);
    final ok = !_paid || (amount != null && amount > 0);
    return AlertDialog(
      title: Text(r.academyName),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 6),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.]'))],
            decoration: InputDecoration(
              labelText: 'المبلغ (${r.currency == 'USD' ? r'$' : 'جنيه'})',
              helperText: r.amount == null && r.suggestedPrice != null
                  ? 'سعر الباقة الحالي — عدّله للمبلغ اللي اتدفع فعلاً'
                  : null,
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _paid,
            title: const Text('مدفوع (يتحسب في الإيرادات)'),
            onChanged: (v) => setState(() => _paid = v ?? false),
          ),
          if (_paid)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text('تاريخ الدفع: ${_date == null ? 'النهارده' : _ymd.format(_date!)}'),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date ?? DateTime.now(),
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now(),
                  locale: const Locale('ar'),
                );
                if (picked != null && mounted) setState(() => _date = picked);
              },
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton(
          onPressed: ok
              ? () => Navigator.pop(context, <String, dynamic>{
                    'paid': _paid,
                    'amount': amount,
                    if (_paid && _date != null) 'paidOn': _ymd.format(_date!),
                  })
              : null,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
