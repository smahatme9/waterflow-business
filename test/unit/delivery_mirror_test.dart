import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/models/delivery_model.dart';
import 'package:waterflow_business/data/models/enums.dart';
import 'package:waterflow_business/data/repositories/firebase_water_repository.dart';

DeliveryModel _delivery({String customerId = 'c1'}) => DeliveryModel(
      id: 'd1',
      customerId: customerId,
      customerName: 'Test',
      staffId: 's1',
      dateKey: '2026-12-18',
      items: const [
        DeliveryItem(productId: 'jar_20l', productName: '20L Jar', delivered: 2, emptyReturned: 1, rate: 30),
      ],
      amountPaid: 0,
      paymentMode: PaymentMode.credit,
      timestamp: 1,
    );

void main() {
  group('FirebaseWaterRepository.deliveryMirrorUpdates (BUG-04)', () {
    test('writes the delivery and its per-customer mirror in one update', () {
      final updates = FirebaseWaterRepository.deliveryMirrorUpdates('vA', _delivery());
      expect(updates.keys, [
        'deliveries/vA/2026-12-18/d1',
        'customerDeliveries/vA/c1/2026-12-18/d1',
      ]);
      expect(updates['deliveries/vA/2026-12-18/d1'], _delivery().toJson());
      expect(updates['customerDeliveries/vA/c1/2026-12-18/d1'], _delivery().toJson());
    });

    test('delete removes both copies', () {
      final updates = FirebaseWaterRepository.deliveryMirrorUpdates('vA', _delivery(), remove: true);
      expect(updates.length, 2);
      expect(updates.values.every((v) => v == null), isTrue);
    });

    test('delivery without customerId is not mirrored under an empty path', () {
      final updates = FirebaseWaterRepository.deliveryMirrorUpdates('vA', _delivery(customerId: ''));
      expect(updates.keys, ['deliveries/vA/2026-12-18/d1']);
    });
  });
}
