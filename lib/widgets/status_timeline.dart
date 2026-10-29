// Shared request-pipeline timeline, used by the resident detail screen and
// the staff review page so both roles see the same full journey:
// stages reached are done, the request's status is current, the rest are
// upcoming — never a single bare history node with a raw timestamp.
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'common.dart';

/// Canonical request pipeline. Exception/terminal states
/// (Needs Correction / Rejected / Cancelled) branch off it.
const statusPipeline = [
  'Submitted',
  'Under Review',
  'Processing',
  'Ready for Pickup',
  'Completed',
];

const stageIcons = {
  'Submitted': Icons.send_outlined,
  'Under Review': Icons.search,
  'Processing': Icons.autorenew,
  'Ready for Pickup': Icons.inventory_2_outlined,
  'Completed': Icons.check,
  'Needs Correction': Icons.edit_outlined,
  'Rejected': Icons.block,
  'Cancelled': Icons.cancel_outlined,
};

enum TimelineState { done, current, todo, attention, blocked }

class TimelineNode {
  TimelineNode(this.label, this.state, {this.sub = '', this.remarks});
  final String label;
  final TimelineState state;
  final String sub;
  final String? remarks;
}

/// Full pipeline nodes for [req]: stages reached are done, the request's
/// status is current, the rest are upcoming — so a new request already
/// shows where it is headed instead of one bare node.
List<TimelineNode> buildTimelineNodes(
    Map<String, dynamic> req, List<Map<String, dynamic>> history) {
  final status = '${req['status'] ?? ''}';
  final updated = '${req['updated_at'] ?? req['created_at'] ?? ''}';
  // Latest timestamp + remarks per status (history is chronological).
  final stamps = <String, String>{};
  final notes = <String, String>{};
  for (final h in history) {
    final s = '${h['new_status'] ?? h['status'] ?? ''}';
    if (s.isEmpty) continue;
    final t = '${h['created_at'] ?? ''}';
    if (t.isNotEmpty) stamps[s] = t;
    final r = '${h['remarks'] ?? ''}';
    if (r.isNotEmpty) notes[s] = r;
  }
  String sub(String s, {String? fallback, bool pending = false}) {
    final f = formatTimelineDateTime(stamps[s] ?? fallback ?? '');
    if (f.isNotEmpty) return f;
    return pending ? 'Pending' : '';
  }

  final k = statusPipeline.indexOf(status);
  if (k >= 0) {
    return [
      for (int i = 0; i < statusPipeline.length; i++)
        if (i < k)
          TimelineNode(statusPipeline[i], TimelineState.done,
              sub: sub(statusPipeline[i]), remarks: notes[statusPipeline[i]])
        else if (i == k)
          TimelineNode(statusPipeline[i], TimelineState.current,
              sub: sub(statusPipeline[i], fallback: updated),
              remarks: notes[statusPipeline[i]] ??
                  (((req['staff_remarks'] as String?)?.trim().isNotEmpty ==
                          true)
                      ? '${req['staff_remarks']}'
                      : null))
        else
          TimelineNode(statusPipeline[i], TimelineState.todo,
              sub: 'Pending'),
    ];
  }

  // Branched states: furthest pipeline stage reached stays done, then
  // the exception/terminal state is the current node. Later stages are
  // only shown when the request can still move forward.
  if (status == 'Needs Correction' ||
      status == 'Rejected' ||
      status == 'Cancelled') {
    int furthest = 0;
    for (final h in history) {
      final idx =
          statusPipeline.indexOf('${h['new_status'] ?? h['status'] ?? ''}');
      if (idx > furthest) furthest = idx;
    }
    final state = status == 'Needs Correction'
        ? TimelineState.attention
        : TimelineState.blocked;
    final remark = notes[status] ??
        ((req['staff_remarks'] as String?)?.trim().isNotEmpty == true
            ? '${req['staff_remarks']}'
            : null);
    return [
      for (int i = 0; i <= furthest && i < statusPipeline.length; i++)
        TimelineNode(statusPipeline[i], TimelineState.done,
            sub: sub(statusPipeline[i]), remarks: notes[statusPipeline[i]]),
      TimelineNode(status, state,
          sub: sub(status, fallback: updated), remarks: remark),
      if (status == 'Needs Correction')
        for (int i = furthest + 1; i < statusPipeline.length; i++)
          TimelineNode(statusPipeline[i], TimelineState.todo,
              sub: 'Pending'),
    ];
  }

  // Unknown status: fall back to raw history rows, newest last.
  if (history.isEmpty) return [];
  return [
    for (int i = 0; i < history.length; i++)
      TimelineNode(
        '${history[i]['new_status'] ?? history[i]['status'] ?? status}',
        i == history.length - 1 ? TimelineState.current : TimelineState.done,
        sub: sub(
            '${history[i]['new_status'] ?? history[i]['status'] ?? ''}',
            fallback: updated),
        remarks: ('${history[i]['remarks'] ?? ''}').isNotEmpty
            ? '${history[i]['remarks']}'
            : null,
      ),
  ];
}

/// `2026-10-16T20:36:00.028880` -> `Oct 16, 2026 · 8:36 PM`.
/// Returns '' for unparseable input so callers can hide the line.
String formatTimelineDateTime(String iso) {
  final d = parseServerStamp(iso);
  if (d == null) return '';
  return formatTimelineStamp(d);
}

/// Same rendering for a timestamp we already have as [DateTime] — device
/// drafts carry local DateTimes that must not go through the ISO round trip.
String formatTimelineStamp(DateTime d) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final mm = d.minute.toString().padLeft(2, '0');
  final ap = d.hour < 12 ? 'AM' : 'PM';
  return '${months[d.month - 1]} ${d.day}, ${d.year} · $h12:$mm $ap';
}

/// One timeline row. The connector renders between nodes only —
/// never dangling past the last one.
class TimelineNodeRow extends StatelessWidget {
  const TimelineNodeRow(this.node, this.isLast, {super.key});
  final TimelineNode node;
  final bool isLast;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final Color dotBg;
    final Color dotBorder;
    final Color iconColor;
    final IconData icon;
    final Color labelColor;
    switch (node.state) {
      case TimelineState.done:
        dotBg = c.surface;
        dotBorder = c.primary;
        iconColor = c.primary;
        icon = Icons.check;
        labelColor = c.ink;
        break;
      case TimelineState.current:
        // *Fill roles, not the interactive ones: the glyph on top is white,
        // and dark mode's primary/accent are light pastels meant for text.
        dotBg = c.primaryFill;
        dotBorder = c.primaryFill;
        iconColor = c.onBrand;
        icon = stageIcons[node.label] ?? Icons.search;
        labelColor = c.ink;
        break;
      case TimelineState.attention:
        dotBg = c.accentFill;
        dotBorder = c.accentFill;
        iconColor = c.onBrand;
        icon = stageIcons[node.label] ?? Icons.edit_outlined;
        labelColor = c.ink;
        break;
      case TimelineState.blocked:
        dotBg = c.redFill;
        dotBorder = c.redFill;
        iconColor = c.onBrand;
        icon = stageIcons[node.label] ?? Icons.close;
        labelColor = c.ink;
        break;
      case TimelineState.todo:
        dotBg = c.surface;
        dotBorder = c.timelineDot;
        iconColor = c.timelineDot;
        icon = Icons.circle_outlined;
        labelColor = c.mutedSoft;
        break;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 27,
          child: Column(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: dotBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: dotBorder, width: 2),
                  boxShadow: node.state == TimelineState.current
                      ? [
                          BoxShadow(
                            color: c.primary.withValues(alpha: 0.65),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                            spreadRadius: -6,
                          ),
                        ]
                      : null,
                ),
                child: Icon(icon, size: 14, color: iconColor),
              ),
              if (!isLast)
                Container(
                  width: 2,
                  height: 30,
                  color: node.state == TimelineState.done
                      ? c.primary.withValues(alpha: 0.45)
                      : c.timelineLine,
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(node.label,
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: labelColor)),
                if (node.sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(node.sub,
                        style: TextStyle(
                            fontSize: AppTokens.fsEyebrow, color: c.muted)),
                  ),
                if ((node.remarks ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(node.remarks!,
                        style: TextStyle(
                            fontSize: AppTokens.fsMeta, color: c.muted)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

