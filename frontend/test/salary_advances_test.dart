import 'package:basketball_academy/features/payroll/data/models/payroll_model.dart';
import 'package:basketball_academy/features/payroll/presentation/screens/salary_advances_screen.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _payroll([Map<String, dynamic> extra = const {}]) => {
      '_id': 'p1',
      'academyId': 'a1',
      'staffId': {'_id': 's1', 'fullName': 'كابتن محمد', 'position': 'مدرب'},
      'month': '2026-12',
      'baseSalary': 5000,
      'monthlyAttendanceTarget': 20,
      'presentCount': 20,
      'absentCount': 0,
      'deductionType': 'fixed',
      'deductionValue': 0,
      'deductionAmount': 0,
      'netSalary': 4000,
      'status': 'pending',
      ...extra,
    };

void main() {
  test('payroll with an advance deduction', () {
    final e = PayrollModel.fromJson(_payroll({
      'netBeforeAdvances': 5000,
      'advanceDeductionTotal': 1000,
    })).toEntity();
    expect(e.advanceDeduction, 1000);
    expect(e.netBeforeAdvances, 5000);
    expect(e.netSalary, 4000);
  });

  test('legacy payroll (old server) has no advance fields', () {
    final e = PayrollModel.fromJson(_payroll()).toEntity();
    expect(e.advanceDeduction, 0);
    expect(e.netBeforeAdvances, 4000);
  });

  test('advance parsing and labels', () {
    final a = SalaryAdvance.fromJson({
      '_id': 'x', 'staffId': 's1', 'staffName': 'كابتن محمد', 'amount': 900,
      'date': '2026-12-05', 'startMonth': '2026-12', 'installments': 3,
      'deductedPaid': 300, 'scheduled': 300, 'remaining': 300, 'installment': 300,
      'status': 'partial',
    });
    expect(a.statusLabel, 'جاري الخصم');
    expect(a.canDelete, isFalse);
    expect(a.isSettled, isFalse);

    final fresh = SalaryAdvance.fromJson({
      '_id': 'y', 'staffId': 's1', 'amount': 500, 'date': '2026-12-05', 'startMonth': '2026-12',
    });
    expect(fresh.installments, 1);
    expect(fresh.canDelete, isTrue);
    expect(fresh.statusLabel, 'لم تُخصم بعد');
  });
}
