// The ladder helpers that drive the sign-in meter.
import 'package:barangay_flow/api/secure_auth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cfg = SecureConfig.defaults();

  test('the ladder is 3 / 6 / 9 with the seeded durations', () {
    expect(cfg.lockoutTiers.map((t) => t.failures), [3, 6, 9]);
    expect(cfg.lockoutTiers.map((t) => t.seconds), [18, 36, 72]);
  });

  test('nextLockAt walks the ladder then reports exhaustion', () {
    expect(cfg.nextLockAt(0), 3);
    expect(cfg.nextLockAt(1), 3);
    expect(cfg.nextLockAt(2), 3);
    // Past the first lock the next one is the 6-failure tier, not 3 again.
    expect(cfg.nextLockAt(3), 6);
    expect(cfg.nextLockAt(5), 6);
    expect(cfg.nextLockAt(6), 9);
    expect(cfg.nextLockAt(8), 9);
    // Past the last rung the longest lock repeats: no next threshold.
    expect(cfg.nextLockAt(9), isNull);
    expect(cfg.nextLockAt(40), isNull);
  });

  test('nextLockSeconds names the lock that is about to happen', () {
    expect(cfg.nextLockSeconds(0), 18);
    expect(cfg.nextLockSeconds(2), 18);
    expect(cfg.nextLockSeconds(3), 36);
    expect(cfg.nextLockSeconds(6), 72);
    // Exhausted: the longest lock is what repeats.
    expect(cfg.nextLockSeconds(9), 72);
    expect(cfg.nextLockSeconds(40), 72);
  });

  test('tierFor reports the rung already served', () {
    expect(cfg.tierFor(0), isNull);
    expect(cfg.tierFor(2), isNull);
    expect(cfg.tierFor(3)?.seconds, 18);
    expect(cfg.tierFor(5)?.seconds, 18);
    expect(cfg.tierFor(6)?.seconds, 36);
    expect(cfg.tierFor(9)?.seconds, 72);
    expect(cfg.tierFor(40)?.seconds, 72);
  });
}
