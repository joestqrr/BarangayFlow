// Backend stamps are naive UTC and the widgets render them in the device's
// local time. Assertions that hardcode the resulting day therefore pass in
// one timezone and fail in another (an evening UTC stamp rolls into the next
// day anywhere east of UTC+3). Derive the label instead.
import 'package:barangay_flow/widgets/common.dart';
import 'package:barangay_flow/widgets/status_timeline.dart';

/// The date part — `Oct 16, 2026` — the UI shows for [iso] on this device.
String shownDate(String iso) =>
    formatTimelineStamp(parseServerStamp(iso)!).split(' · ').first;
