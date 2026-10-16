// Fictional sample data copied from prototype src/App.tsx. No real PII.
import 'package:flutter/material.dart';

enum ReqStatus {
  submitted('Submitted'),
  underReview('Under Review'),
  processing('Processing'),
  needsCorrection('Needs Correction'),
  readyForPickup('Ready for Pickup');

  const ReqStatus(this.label);
  final String label;
}

class MockRequest {
  const MockRequest({
    required this.ref,
    required this.resident,
    required this.type,
    required this.status,
    required this.updated,
  });
  final String ref;
  final String resident;
  final String type;
  final ReqStatus status;
  final String updated;
}

class MockData {
  static const ref = 'BF-2026-000123';
  static const requests = [
    MockRequest(
      ref: ref,
      resident: 'Maria Santos',
      type: 'Barangay Clearance',
      status: ReqStatus.underReview,
      updated: 'Mar 18, 2026',
    ),
    MockRequest(
      ref: 'BF-2026-000121',
      resident: 'Paolo Reyes',
      type: 'Certificate of Residency',
      status: ReqStatus.submitted,
      updated: 'Mar 18, 2026',
    ),
    MockRequest(
      ref: 'BF-2026-000117',
      resident: 'Elena Cruz',
      type: 'Certificate of Indigency',
      status: ReqStatus.processing,
      updated: 'Mar 17, 2026',
    ),
    MockRequest(
      ref: 'BF-2026-000108',
      resident: 'Gabriel Lim',
      type: 'Barangay Clearance',
      status: ReqStatus.needsCorrection,
      updated: 'Mar 16, 2026',
    ),
    MockRequest(
      ref: 'BF-2026-000099',
      resident: 'Andrea Flores',
      type: 'Certificate of Residency',
      status: ReqStatus.readyForPickup,
      updated: 'Mar 15, 2026',
    ),
  ];

  static String initials(String name) =>
      name.split(' ').map((p) => p.isEmpty ? '' : p[0]).join();

  static IconData docIcon(String type) {
    if (type.contains('Residency')) return Icons.home_outlined;
    if (type.contains('Indigency')) return Icons.volunteer_activism_outlined;
    return Icons.verified_user_outlined;
  }
}
