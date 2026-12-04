// نافذة اختيار الباقة لتفعيل/تعديل اشتراك الأكاديمية (Super Admin).
//
// تحاكي بصرياً صفحة "اشتراك النظام" التي يراها مدير الأكاديمية:
// بطاقات باقات ملوّنة + ChoiceChips للمدة + خانة تفعيل حسابات اللاعبين +
// ملخّص للطلب. لا تُجري أي استدعاء API — تُرجع فقط اختيار المستخدم عبر
// [SubscriptionPlanResult]، وتتولى الشاشة استدعاء نفس الـ API الحالية.
import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/constants/platform_pricing.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

// ─── نماذج البيانات الثابتة (مطابقة لأسعار صفحة اشتراك النظام) ─────────────────

class _Package {
  final String title; // مثال: "حتى 100 لاعب"
  final int maxPlayers;
  final Color color;
  const _Package({
    required this.title,
    required this.maxPlayers,
    required this.color,
  });

  /// أسعار الجنيه الأساسية بترتيب [_durations] (من platform_pricing).
  List<int> get prices => packagePricesEgp[maxPlayers]!;
}

const _packages = <_Package>[
  _Package(
    title: 'حتى 100 لاعب',
    maxPlayers: 100,
    color: Color(0xFF2D9748), // أخضر
  ),
  _Package(
    title: 'حتى 200 لاعب',
    maxPlayers: 200,
    color: Color(0xFF2563EB), // أزرق
  ),
  _Package(
    title: 'حتى 300 لاعب',
    maxPlayers: 300,
    color: Color(0xFF7C3AED), // بنفسجي
  ),
];

class _Duration {
  final String label;
  final int months;
  const _Duration(this.label, this.months);
}

const _durations = <_Duration>[
  _Duration('شهر', 1),
  _Duration('3 أشهر', 3),
  _Duration('6 أشهر', 6),
  _Duration('سنة', 12),
];

// السعر السنوي لخدمة تفعيل حسابات اللاعبين (من platform_pricing).
const int _playerAccountsPrice = playerAccountsPriceEgp;

// خيارات حالة الاشتراك المتاحة في وضع التعديل.
const _statusOptions = <(String, String)>[
  ('active', 'نشط'),
  ('suspended', 'معلّق'),
  ('expired', 'منتهٍ'),
];

final _ymd = DateFormat('yyyy-MM-dd', 'en');

int _durationIndexFromMonths(int? months) {
  if (months == null) return 3; // سنة افتراضياً
  final i = _durations.indexWhere((d) => d.months == months);
  return i >= 0 ? i : 3;
}

int? _packageIndexFromMaxPlayers(int? maxPlayers) {
  if (maxPlayers == null) return null;
  final i = _packages.indexWhere((p) => p.maxPlayers == maxPlayers);
  return i >= 0 ? i : null;
}

// ─── نتيجة الاختيار المُعادة إلى الشاشة ────────────────────────────────────────

class SubscriptionPlanResult {
  /// هل تُرسل المدة؟ في التعديل: فقط إذا تغيّرت فعلاً.
  final bool sendDuration;

  /// العدد المكتوب (قد يختلف عن الباقة: 300 ← 400)؛ null = بلا تغيير.
  final int? maxPlayers;
  final int? packageSize;
  final int durationMonths; // 1 | 3 | 6 | 12
  final String plan; // 'month' | 'year'
  final bool playerPortalEnabled;

  /// حالة الاشتراك — في وضع التعديل وفقط إذا تغيّرت.
  final String? status;

  // الدفع وبداية التجديد — في التفعيل فقط.
  final double? amount;
  final bool paid;
  final String? paidOn;
  final bool fromCurrentEnd;

  const SubscriptionPlanResult({
    required this.sendDuration,
    required this.maxPlayers,
    this.packageSize,
    required this.durationMonths,
    required this.plan,
    required this.playerPortalEnabled,
    this.status,
    this.amount,
    this.paid = false,
    this.paidOn,
    this.fromCurrentEnd = false,
  });
}

/// يعرض نافذة اختيار الباقة. يُرجع [SubscriptionPlanResult] عند الضغط على زر
/// التأكيد، أو null عند الإلغاء.
///
/// [editMode] = true لعرض عناصر التعديل (حالة الاشتراك) وزر "حفظ التعديلات".
Future<SubscriptionPlanResult?> showSubscriptionPlanDialog(
  BuildContext context, {
  required String academyName,

  /// عملة الأكاديمية — تحدد عرض الأسعار بالجنيه (مصر) أو بالدولار (غيرها).
  String? academyCurrency,
  bool editMode = false,
  int? currentMaxPlayers,
  int? currentDurationMonths,
  bool currentPortalEnabled = false,
  String currentStatus = 'active',
  int? currentPackageSize,

  /// لم تسجّل اشتراكاً قط: التعديل لا يعرض الباقات (التفعيل هو الطريق).
  bool neverSubscribed = false,
  int playerCount = 0,

  /// نهاية الاشتراك المدفوع الساري — يتيح التجديد من بعدها.
  DateTime? renewFrom,
}) {
  return showDialog<SubscriptionPlanResult>(
    context: context,
    builder: (_) => _SubscriptionPlanDialog(
      academyName: academyName,
      pricing: PlatformPricing.forCurrency(academyCurrency),
      editMode: editMode,
      currentMaxPlayers: currentMaxPlayers,
      currentDurationMonths: currentDurationMonths,
      currentPortalEnabled: currentPortalEnabled,
      currentStatus: currentStatus,
      currentPackageSize: currentPackageSize,
      neverSubscribed: neverSubscribed,
      playerCount: playerCount,
      renewFrom: renewFrom,
    ),
  );
}

class _SubscriptionPlanDialog extends StatefulWidget {
  final String academyName;
  final PlatformPricing pricing;
  final bool editMode;
  final int? currentMaxPlayers;
  final int? currentDurationMonths;
  final bool currentPortalEnabled;
  final String currentStatus;
  final int? currentPackageSize;
  final bool neverSubscribed;
  final int playerCount;
  final DateTime? renewFrom;

  const _SubscriptionPlanDialog({
    required this.academyName,
    required this.pricing,
    required this.editMode,
    required this.currentMaxPlayers,
    required this.currentDurationMonths,
    required this.currentPortalEnabled,
    required this.currentStatus,
    required this.currentPackageSize,
    required this.neverSubscribed,
    required this.playerCount,
    required this.renewFrom,
  });

  @override
  State<_SubscriptionPlanDialog> createState() =>
      _SubscriptionPlanDialogState();
}

class _SubscriptionPlanDialogState extends State<_SubscriptionPlanDialog> {
  late int? _selectedPkg;
  late int _selectedDur;
  late bool _portal;
  late String _status;
  late final String _initialStatus;
  final _count = TextEditingController();
  final _amount = TextEditingController();
  bool _paid = false;
  DateTime? _paidOn;

  /// كتب المستخدم مبلغاً بنفسه: لا يُستبدل بسعر الجدول عند تغيير الاختيارات.
  bool _amountEdited = false;
  late bool _fromCurrentEnd = widget.renewFrom != null;

  @override
  void dispose() {
    _count.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // في التفعيل: باقة 200 افتراضياً. في التعديل: الباقة الحالية إن كانت قياسية.
    final current = _packageIndexFromMaxPlayers(
        widget.currentPackageSize ?? widget.currentMaxPlayers);
    _selectedPkg = widget.editMode ? current : (current ?? 1);
    // باقة معدّلة (300 ← 400) تحتفظ بعددها عند التجديد.
    final players = widget.editMode || current != null
        ? widget.currentMaxPlayers
        : _packages[_selectedPkg!].maxPlayers;
    _count.text = '${players ?? ''}';
    _selectedDur = _durationIndexFromMonths(widget.currentDurationMonths);
    _portal = widget.currentPortalEnabled;
    _status = _statusOptions.any((s) => s.$1 == widget.currentStatus)
        ? widget.currentStatus
        : 'active';
    _initialStatus = _status;
    _resetAmount();
  }

  _Package? get _pkg => _selectedPkg != null ? _packages[_selectedPkg!] : null;

  int get _basePrice => _pkg?.prices[_selectedDur] ?? 0;
  int get _addonPrice => _portal ? _playerAccountsPrice : 0;

  int? get _players => int.tryParse(_count.text);
  double? get _money => double.tryParse(_amount.text);

  /// أكاديمية لم تشترك: التعديل بلا باقات.
  bool get _packagesShown => !(widget.editMode && widget.neverSubscribed);

  String get _tablePrice => _pkg == null
      ? ''
      : '${widget.pricing.price(_basePrice) + widget.pricing.price(_addonPrice)}';

  /// المبلغ يتبع سعر الجدول عند تغيير الباقة/المدة/الإضافة — إلا إذا كتبه
  /// المستخدم بنفسه، فيبقى كما كتبه.
  void _resetAmount({bool force = false}) {
    if (_amountEdited && !force) return;
    _amountEdited = false;
    _amount.text = _tablePrice;
  }

  void _selectPackage(int i) {
    if (_selectedPkg == i) return;
    setState(() {
      _selectedPkg = i;
      _count.text = '${_packages[i].maxPlayers}';
      _resetAmount();
    });
  }

  void _setPortal(bool v) => setState(() {
        _portal = v;
        _resetAmount();
      });

  bool get _valid {
    // حد قديم (0 مثلاً) لم يُلمس لا يمنع حفظ باقي التعديلات.
    final untouched = widget.editMode && _players == widget.currentMaxPlayers;
    if (_packagesShown && !untouched && (_players ?? 0) < 1) return false;
    if (widget.editMode) return true;
    return _selectedPkg != null && (!_paid || (_money ?? 0) > 0);
  }

  void _confirm() {
    final months = _durations[_selectedDur].months;
    final countChanged = _packagesShown &&
        (_players != widget.currentMaxPlayers ||
            (_pkg != null && _pkg!.maxPlayers != widget.currentPackageSize));
    Navigator.pop(
      context,
      SubscriptionPlanResult(
        sendDuration: !widget.editMode ||
            (_packagesShown &&
                _pkg != null &&
                months != widget.currentDurationMonths),
        maxPlayers: !widget.editMode || countChanged ? _players : null,
        packageSize: _pkg?.maxPlayers,
        durationMonths: months,
        plan: months == 12 ? 'year' : 'month',
        playerPortalEnabled: _portal,
        status: widget.editMode && _status != _initialStatus ? _status : null,
        amount: widget.editMode ? null : _money,
        paid: !widget.editMode && _paid,
        paidOn: _paid && _paidOn != null ? _ymd.format(_paidOn!) : null,
        fromCurrentEnd: !widget.editMode && _fromCurrentEnd,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = _pkg?.color ?? AppColors.primary;
    final canConfirm = _valid;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(accent),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.editMode) ...[
                      _statusSelector(),
                      const SizedBox(height: 16),
                    ],
                    if (!_packagesShown)
                      const Text(
                        'الأكاديمية دي لسه مسجّلتش اشتراك. علشان تسجّل لها باقة استخدم زرار "تفعيل اشتراك".',
                        style:
                            TextStyle(fontSize: 13, color: AppColors.grey700),
                      )
                    else ...[
                      const _MiniTitle(
                          icon: Icons.workspace_premium_outlined,
                          title: 'اختر الباقة'),
                      const SizedBox(height: 12),
                      for (var i = 0; i < _packages.length; i++) ...[
                        _PackageCard(
                          package: _packages[i],
                          pricing: widget.pricing,
                          selected: _selectedPkg == i,
                          durationIndex: _selectedDur,
                          onSelect: () => _selectPackage(i),
                          onDuration: (d) => setState(() {
                            _selectedDur = d;
                            _resetAmount();
                          }),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 4),
                      _countField(),
                    ],
                    if (_packagesShown &&
                        widget.editMode &&
                        _selectedPkg == null) ...[
                      const SizedBox(height: 12),
                      _legacyHint(),
                    ],
                    const SizedBox(height: 16),
                    _portalCheckbox(accent),
                    const SizedBox(height: 16),
                    if (!widget.editMode) ...[
                      if (widget.renewFrom != null) ...[
                        _renewalStart(),
                        const SizedBox(height: 16),
                      ],
                      _payment(accent),
                      const SizedBox(height: 16),
                    ],
                    _summary(accent),
                  ],
                ),
              ),
            ),
            _actions(accent, canConfirm),
          ],
        ),
      ),
    );
  }

  Widget _header(Color accent) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.editMode
                  ? Icons.edit_outlined
                  : Icons.workspace_premium_rounded,
              color: accent,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.editMode ? 'تعديل الاشتراك' : 'تفعيل اشتراك',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.grey900),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.academyName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 13, color: AppColors.grey600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _countField() {
    final tooFew = _players != null && _players! < widget.playerCount;
    return TextField(
      key: const Key('playersCount'),
      controller: _count,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      decoration: InputDecoration(
        labelText: 'عدد اللاعبين المسموح',
        helperText: tooFew
            ? 'تنبيه: الأكاديمية عندها ${widget.playerCount} لاعب، ومش هتقدر تضيف لاعبين جداد'
            : 'تقدر تغيّر العدد (مثلاً باقة 300 تبقى 400). السعر مش بيتغير لوحده.',
        helperMaxLines: 2,
        helperStyle:
            TextStyle(color: tooFew ? AppColors.error : AppColors.grey600),
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _renewalStart() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _MiniTitle(
            icon: Icons.event_repeat_outlined, title: 'بداية الاشتراك الجديد'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          ChoiceChip(
            label: Text('بعد الحالي (${_ymd.format(widget.renewFrom!.toLocal())})'),
            selected: _fromCurrentEnd,
            onSelected: (_) => setState(() => _fromCurrentEnd = true),
          ),
          ChoiceChip(
            label: const Text('من النهارده'),
            selected: !_fromCurrentEnd,
            onSelected: (_) => setState(() => _fromCurrentEnd = false),
          ),
        ]),
        if (!_fromCurrentEnd)
          const Text('الأيام الباقية في الاشتراك الحالي هتضيع.',
              style: TextStyle(fontSize: 12, color: AppColors.error)),
      ],
    );
  }

  Widget _payment(Color accent) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _MiniTitle(icon: Icons.payments_outlined, title: 'الدفع'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('amount'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: const [AmountInputFormatter()],
          decoration: InputDecoration(
            labelText: 'المبلغ (${widget.pricing.unitShort})',
            helperText: _amountEdited
                ? 'المبلغ ده هو اللي هيتسجل، حتى لو غيّرت الباقة أو المدة'
                : 'سعر الجدول — اكتب المبلغ اللي اتفقت عليه لو مختلف',
            helperMaxLines: 2,
            border: const OutlineInputBorder(),
            suffixIcon: _amountEdited && _amount.text != _tablePrice
                ? IconButton(
                    key: const Key('resetAmount'),
                    tooltip: 'رجّع سعر الجدول',
                    icon: const Icon(Icons.restart_alt),
                    onPressed: () => setState(() => _resetAmount(force: true)),
                  )
                : null,
          ),
          onChanged: (_) => setState(() => _amountEdited = true),
        ),
        CheckboxListTile(
          key: const Key('paid'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: accent,
          value: _paid,
          title: const Text('مدفوع'),
          subtitle: Text(_paid
              ? 'هيتحسب في الإيرادات'
              : 'مش هيتحسب في الإيرادات، وتقدر تعلّمه مدفوع بعدين من السجل'),
          onChanged: (v) => setState(() => _paid = v ?? false),
        ),
        if (_paid)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(
                'تاريخ الدفع: ${_paidOn == null ? 'النهارده' : _ymd.format(_paidOn!)}'),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _paidOn ?? DateTime.now(),
                firstDate: DateTime(2024),
                lastDate: DateTime.now(),
                locale: const Locale('ar'),
              );
              if (picked != null && mounted) setState(() => _paidOn = picked);
            },
          ),
      ],
    );
  }

  Widget _statusSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _MiniTitle(icon: Icons.tune_outlined, title: 'حالة الاشتراك'),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: [
            for (final s in _statusOptions)
              ButtonSegment(
                value: s.$1,
                label: Text(s.$1 == 'active' && widget.neverSubscribed
                    ? 'تجريبي'
                    : s.$2),
              ),
          ],
          selected: {_status},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _status = s.first),
        ),
      ],
    );
  }

  Widget _legacyHint() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warningLight,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'الحد الحالي: ${widget.currentMaxPlayers ?? '-'} لاعب (غير قياسي). '
              'لن يتغيّر إلا إذا اخترت باقة أو كتبت عدداً جديداً.',
              style: const TextStyle(fontSize: 12, color: AppColors.grey700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _portalCheckbox(Color accent) {
    return InkWell(
      onTap: () => _setPortal(!_portal),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.grey50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _portal ? accent : AppColors.grey200),
        ),
        child: Row(
          children: [
            Checkbox(
              value: _portal,
              activeColor: accent,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (v) => _setPortal(v ?? false),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                'تفعيل حسابات اللاعبين (+${widget.pricing.format(_playerAccountsPrice)}/سنة)',
                style: const TextStyle(fontSize: 13, color: AppColors.grey800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(Color accent) {
    final pkgLabel =
        _players != null ? 'حتى $_players لاعب' : 'لم تُحدَّد';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined,
                  size: 18, color: AppColors.secondary),
              SizedBox(width: 8),
              Text('ملخّص الطلب',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.secondary)),
            ],
          ),
          const SizedBox(height: 10),
          _summaryRow('الباقة المختارة', pkgLabel),
          if (_packagesShown)
            _summaryRow('المدة', _durations[_selectedDur].label),
          if (_pkg != null)
            _summaryRow('السعر الأساسي', widget.pricing.format(_basePrice)),
          if (_portal)
            _summaryRow('تفعيل حسابات اللاعبين',
                widget.pricing.format(_playerAccountsPrice)),
          if (_pkg != null) ...[
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('سعر الجدول',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                Text(widget.pricing.formatSum([_basePrice, _addonPrice]),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: accent)),
              ],
            ),
            if (!widget.editMode) ...[
              const SizedBox(height: 6),
              _summaryRow(
                'المبلغ اللي هيتسجل',
                _money == null
                    ? 'غير محدد'
                    : '${NumberFormat('#,##0.##', 'en').format(_money)} ${widget.pricing.unitShort}',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 13, color: AppColors.grey700)),
          Text(value,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.grey900)),
        ],
      ),
    );
  }

  Widget _actions(Color accent, bool canConfirm) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                onPressed: canConfirm ? _confirm : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.check_circle_outline, size: 20),
                label: Text(
                  widget.editMode ? 'حفظ التعديلات' : 'تفعيل الاشتراك',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── بطاقة الباقة (قابلة للاختيار) ────────────────────────────────────────────

class _PackageCard extends StatelessWidget {
  final _Package package;
  final PlatformPricing pricing;
  final bool selected;
  final int durationIndex;
  final VoidCallback onSelect;
  final ValueChanged<int> onDuration;

  const _PackageCard({
    required this.package,
    required this.pricing,
    required this.selected,
    required this.durationIndex,
    required this.onSelect,
    required this.onDuration,
  });

  @override
  Widget build(BuildContext context) {
    final price = pricing.price(package.prices[durationIndex]);
    final duration = _durations[durationIndex];
    final minPriceEgp = package.prices.reduce((a, b) => a < b ? a : b);

    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected
              ? package.color.withValues(alpha: 0.05)
              : AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? package.color : AppColors.grey200,
            width: selected ? 2 : 1,
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: package.color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.groups_outlined,
                      color: package.color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    package.title,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: package.color),
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? package.color : AppColors.grey400,
                  size: 22,
                ),
              ],
            ),
            if (selected) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _durations.length; i++)
                    ChoiceChip(
                      label: Text(_durations[i].label),
                      selected: durationIndex == i,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: durationIndex == i
                            ? AppColors.white
                            : AppColors.grey700,
                      ),
                      selectedColor: package.color,
                      backgroundColor: AppColors.grey100,
                      side: BorderSide(
                        color: durationIndex == i
                            ? package.color
                            : AppColors.grey200,
                      ),
                      onSelected: (_) => onDuration(i),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$price',
                    style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: package.color,
                        height: 1),
                  ),
                  const SizedBox(width: 6),
                  Text(pricing.unitShort,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.grey600)),
                  const SizedBox(width: 4),
                  Text('/ ${duration.label}',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.grey500)),
                ],
              ),
            ] else ...[
              const SizedBox(height: 6),
              Text('من ${pricing.format(minPriceEgp)}',
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.grey500)),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── عنوان صغير للأقسام داخل النافذة ──────────────────────────────────────────

class _MiniTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  const _MiniTitle({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Text(title,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.grey900)),
      ],
    );
  }
}
