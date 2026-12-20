import 'package:flutter_test/flutter_test.dart';
import 'package:waterflow_business/data/repositories/demo_water_repository.dart';
import 'package:waterflow_business/data/repositories/firebase_water_repository.dart';

void main() {
  group('Step 7a: trial phone claims', () {
    test('a claim value (uid or old true) counts as claimed', () {
      expect(FirebaseWaterRepository.trialPhoneIsClaimed('someUid123'), isTrue);
      expect(FirebaseWaterRepository.trialPhoneIsClaimed(true), isTrue);
    });

    test('no value (or false) counts as not claimed', () {
      expect(FirebaseWaterRepository.trialPhoneIsClaimed(null), isFalse);
      expect(FirebaseWaterRepository.trialPhoneIsClaimed(false), isFalse);
    });

    test('demo repo: claim then release frees the phone again', () async {
      final repo = DemoWaterRepository();
      expect(await repo.isPhoneUsedForTrial('919000000001'), isFalse);
      await repo.claimTrialPhone('919000000001');
      expect(await repo.isPhoneUsedForTrial('919000000001'), isTrue);
      await repo.releaseTrialPhone('919000000001');
      expect(await repo.isPhoneUsedForTrial('919000000001'), isFalse);
    });
  });
}
