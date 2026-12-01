import 'package:basketball_academy/features/groups/data/models/group_model.dart';
import 'package:basketball_academy/features/subscription/data/models/subscription_model.dart';
import 'package:basketball_academy/features/subscription/domain/entities/receipt_entity.dart';
import 'package:basketball_academy/features/subscription/presentation/widgets/subscription_price_section.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _sub([Map<String, dynamic> extra = const {}]) => {
      '_id': 's1',
      'academyId': 'a1',
      'playerId': 'p1',
      'type': 'RENEWAL',
      'amount': 400,
      'startDate': '2026-11-01T00:00:00.000Z',
      'endDate': '2026-12-01T00:00:00.000Z',
      'created_at': '2026-11-01T10:00:00.000Z',
      ...extra,
    };

void main() {
  group('price + discount controller', () {
    test('net = price − discount, only while discount is on', () {
      final c = SubscriptionPriceController();
      c.priceController.text = '500';
      c.discountController.text = '100';
      expect(c.net, 500);
      expect(c.discount, 0);

      c.discountEnabled = true;
      c.recompute();
      expect(c.discount, 100);
      expect(c.net, 400);
      expect(c.netController.text, '400');
      c.dispose();
    });

    test('net never goes below zero (scholarship)', () {
      final c = SubscriptionPriceController()..discountEnabled = true;
      c.priceController.text = '300';
      c.discountController.text = '300';
      expect(c.net, 0);
      c.dispose();
    });

    test('defaults hint by source', () {
      expect(const SubscriptionDefaults(source: 'group', groupName: 'تحت 12').hint,
          'سعر مجموعة تحت 12');
      expect(const SubscriptionDefaults(source: 'last').hint, 'آخر سعر دفعه اللاعب');
      expect(const SubscriptionDefaults().hint, isNull);
    });
  });

  group('subscription discount parsing', () {
    test('discounted subscription', () {
      final e = SubscriptionModel.fromJson(_sub({
        'baseAmount': 500,
        'discount': {'amount': 100, 'reason': 'إخوة'},
      })).toEntity();
      expect(e.hasDiscount, isTrue);
      expect(e.baseAmount, 500);
      expect(e.discountAmount, 100);
      expect(e.discountReason, 'إخوة');
      expect(e.amount, 400);
    });

    test('legacy subscription has no discount', () {
      final e = SubscriptionModel.fromJson(_sub()).toEntity();
      expect(e.hasDiscount, isFalse);
      expect(e.baseAmount, 400);
    });

    test('receipt carries the discount, old server ⇒ none', () {
      final r = ReceiptEntity.fromJson({
        'payment': {'_id': 'p', 'amount': 400, 'date': '2026-11-01T00:00:00.000Z'},
        'subscription': {
          '_id': 's1', 'type': 'RENEWAL', 'amount': 400, 'baseAmount': 500,
          'discountAmount': 100, 'discountReason': 'إخوة',
          'startDate': '2026-11-01T00:00:00.000Z', 'endDate': '2026-12-01T00:00:00.000Z',
        },
      });
      expect(r.hasDiscount, isTrue);
      expect(r.baseAmount, 500);

      final old = ReceiptEntity.fromJson({
        'payment': {'_id': 'p', 'amount': 400, 'date': '2026-11-01T00:00:00.000Z'},
        'subscription': {
          '_id': 's1', 'type': 'RENEWAL', 'amount': 400,
          'startDate': '2026-11-01T00:00:00.000Z', 'endDate': '2026-12-01T00:00:00.000Z',
        },
      });
      expect(old.hasDiscount, isFalse);
      expect(old.baseAmount, 400);
    });
  });

  group('group coach + price parsing', () {
    test('new fields, and legacy group without them', () {
      final g = GroupModel.fromJson({
        '_id': 'g1', 'academyId': 'a1', 'name': 'أ',
        'coachId': 'st1', 'coachName': 'كابتن محمد',
        'customPriceEnabled': true, 'customPrice': 450,
        'created_at': '2026-11-01T10:00:00.000Z',
      }).toEntity();
      expect(g.coachName, 'كابتن محمد');
      expect(g.effectivePrice, 450);

      final legacy = GroupModel.fromJson({
        '_id': 'g2', 'academyId': 'a1', 'name': 'ب',
        'created_at': '2026-11-01T10:00:00.000Z',
      }).toEntity();
      expect(legacy.coachId, isNull);
      expect(legacy.customPriceEnabled, isFalse);
      expect(legacy.effectivePrice, isNull);
    });
  });
}
