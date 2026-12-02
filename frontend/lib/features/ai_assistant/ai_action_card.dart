import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/features/ai_assistant/ai_assistant_data.dart';
import 'package:flutter/material.dart';

/// كارت تأكيد لأمر اقترحه المساعد. لا يُنفَّذ شيء قبل الضغط على "تأكيد".
class AiActionCard extends StatefulWidget {
  final AiAction action;
  final Future<void> Function(Map<String, dynamic> values) onConfirm;
  final Future<void> Function() onCancel;

  /// يظهر بعد تنفيذ دفعة.
  final VoidCallback? onReceipt;

  const AiActionCard({
    super.key,
    required this.action,
    required this.onConfirm,
    required this.onCancel,
    this.onReceipt,
  });

  @override
  State<AiActionCard> createState() => _AiActionCardState();
}

class _AiActionCardState extends State<AiActionCard> {
  final _formKey = GlobalKey<FormState>();
  final _text = <String, TextEditingController>{};
  final _selected = <String, String?>{};
  bool _busy = false;
  String? _missing;

  @override
  void initState() {
    super.initState();
    for (final f in widget.action.fields) {
      if (f.isNumber || f.isText) {
        _text[f.key] = TextEditingController(text: f.displayValue)..addListener(_changed);
      } else {
        _selected[f.key] = f.value?.toString();
      }
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  double _num(String key) => double.tryParse(_text[key]?.text.trim() ?? '') ?? 0;

  /// المطلوب بعد الخصم — يتحدّث مع الكتابة.
  Widget _net() {
    final net = _num('price') - _num('discount');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        net < 0 ? 'الخصم أكبر من السعر' : 'المطلوب بعد الخصم: ${AiActionField.number(net)}',
        style: TextStyle(fontWeight: FontWeight.w800, color: net < 0 ? AppColors.error : AppColors.success),
      ),
    );
  }

  Future<void> _pickDate(AiActionField f) async {
    final current = DateTime.tryParse(_selected[f.key] ?? '') ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _selected[f.key] = '${d.year}-${two(d.month)}-${two(d.day)}');
  }

  Future<void> _pickTime(AiActionField f) async {
    final p = (_selected[f.key] ?? '17:00').split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
    );
    if (t == null || !mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _selected[f.key] = '${two(t.hour)}:${two(t.minute)}');
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    await job();
    if (mounted) setState(() => _busy = false);
  }

  void _confirm() {
    if (!_formKey.currentState!.validate()) return;
    for (final f in widget.action.fields) {
      if ((f.isDate || f.isTime) && _selected[f.key] == null) {
        setState(() => _missing = f.key);
        return;
      }
    }
    _run(() => widget.onConfirm({
          for (final f in widget.action.fields)
            if (_text[f.key] case final c?)
              f.key: f.isNumber ? double.tryParse(c.text.trim()) : c.text.trim(),
          ..._selected,
        }));
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$label: ', style: const TextStyle(color: AppColors.grey600)),
          TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]), style: const TextStyle(fontSize: 14, height: 1.5)),
      );

  Widget _field(AiActionField f) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: f.isDate || f.isTime
            ? InkWell(
                onTap: _busy ? null : () => f.isDate ? _pickDate(f) : _pickTime(f),
                child: InputDecorator(
                  isEmpty: _selected[f.key] == null,
                  decoration: InputDecoration(
                    labelText: f.label,
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: _missing == f.key && _selected[f.key] == null ? 'اختار ${f.label}' : null,
                    suffixIcon: Icon(f.isDate ? Icons.calendar_today_outlined : Icons.schedule, size: 18),
                  ),
                  child: Text(_selected[f.key] ?? ''),
                ),
              )
            : f.isText
            ? TextFormField(
                controller: _text[f.key],
                enabled: !_busy,
                maxLength: f.max?.toInt(),
                decoration: InputDecoration(
                  labelText: f.label,
                  isDense: true,
                  counterText: '',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) => (v ?? '').trim().length < (f.min ?? 0) ? 'اكتب ${f.label}' : null,
              )
            : f.isNumber
            ? TextFormField(
                controller: _text[f.key],
                enabled: !_busy,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: f.label, isDense: true, border: const OutlineInputBorder()),
                validator: (v) {
                  if (f.optional && (v ?? '').trim().isEmpty) return null;
                  final n = double.tryParse((v ?? '').trim());
                  if (n == null || n < (f.min ?? 0)) return 'اكتب رقم صحيح';
                  if (f.max != null && n > f.max! + 0.005) return 'أقصى قيمة ${AiActionField.number(f.max!)}';
                  return null;
                },
              )
            : DropdownButtonFormField<String>(
                initialValue: _selected[f.key],
                isExpanded: true,
                decoration: InputDecoration(labelText: f.label, isDense: true, border: const OutlineInputBorder()),
                items: [
                  for (final o in f.options) DropdownMenuItem(value: o.value, child: Text(o.label)),
                ],
                onChanged: _busy ? null : (v) => _selected[f.key] = v,
                validator: (v) => v == null ? 'اختار ${f.label}' : null,
              ),
      );

  @override
  Widget build(BuildContext context) {
    final a = widget.action;
    final (statusText, color) = switch (a.status) {
      'confirmed' => ('تم ✓ ${a.message}', AppColors.success),
      'failed' => ('لم يتم: ${a.message}', AppColors.error),
      'cancelled' => ('تم الإلغاء', AppColors.grey500),
      'expired' => ('انتهت صلاحية الكارت — اطلب الأمر من جديد', AppColors.grey500),
      'executing' => ('جاري التنفيذ… لو طوّل، راجع صفحة اللاعب', AppColors.warning),
      _ => ('', AppColors.primary),
    };
    return Container(
      width: 420,
      margin: const EdgeInsets.only(top: 8, bottom: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.grey50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 1.4),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Icon(
                switch (a.type) {
                  'payment' => Icons.payments_outlined,
                  'subscription' => Icons.autorenew,
                  'freeze' => Icons.ac_unit,
                  'match' => Icons.sports_outlined,
                  'match_players' => Icons.group_add_outlined,
                  _ => Icons.how_to_reg_outlined,
                },
                color: color,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(a.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 8),
            for (final l in a.lines) _line(l.label, l.value),
            if (a.isPending) ...[
              for (final w in a.warnings)
                Text('⚠ $w', style: const TextStyle(fontSize: 13, color: AppColors.warning, height: 1.5)),
              for (final f in a.fields) ...[
                _field(f),
                if (a.type == 'subscription' && f.key == 'discount') _net(),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _busy ? null : _confirm,
                    child: Text(_busy ? 'لحظة…' : 'تأكيد'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _run(widget.onCancel),
                    child: const Text('إلغاء'),
                  ),
                ),
              ]),
            ] else ...[
              if (a.status == 'confirmed')
                for (final f in a.fields)
                  _line(f.label, f.optional && f.value == null
                      ? (f.key == 'paid' ? 'كامل' : '—')
                      : f.displayValue),
              Text(statusText, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
              if (widget.onReceipt != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: widget.onReceipt,
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('عرض الإيصال'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
