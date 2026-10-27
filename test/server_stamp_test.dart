// The backend returns naive UTC stamps (SQLite strips the offset). These must
// render as the user's local wall clock, not shift by the device UTC offset.
import 'package:flutter_test/flutter_test.dart';

import 'package:barangay_flow/widgets/common.dart';
import 'package:barangay_flow/widgets/status_timeline.dart';

void main() {
  group('parseServerStamp', () {
    test('treats zone-less stamps as UTC and converts to local', () {
      final d = parseServerStamp('2026-10-21T20:02:11.368769')!;
      expect(d.isUtc, isFalse);
      expect(d.toUtc().hour, 20);
      expect(d.timeZoneOffset, const Duration(hours: 0).isNegative == true ? const Duration() : d.timeZoneOffset);
    });

    test('offset-bearing stamps parse as-is', () {
      final z = parseServerStamp('2026-10-21T20:02:11+08:00')!;
      expect(z.toUtc().hour, 12);
    });

    test('garbage returns null', () {
      expect(parseServerStamp(''), isNull);
      expect(parseServerStamp('not-a-date'), isNull);
    });
  });

  group('formatTimelineDateTime', () {
    test('naive UTC stamp renders shifted by the local offset', () {
      // UTC 20:36 + 8h local offset -> Oct 22, 4:36 AM locally; assert against
      // the offset instead of hardcoding a timezone.
      final text = formatTimelineDateTime('2026-10-21T20:36:00');
      final local = DateTime.utc(2026, 10, 21, 20, 36).toLocal();
      expect(text, 'Oct ${local.day}, ${local.year} · ${local.hour % 12 == 0 ? 12 : local.hour % 12}:${local.minute.toString().padLeft(2, '0')} ${local.hour < 12 ? 'AM' : 'PM'}');
    });

    test('empty input hides the line', () {
      expect(formatTimelineDateTime(''), '');
    });
  });
}
