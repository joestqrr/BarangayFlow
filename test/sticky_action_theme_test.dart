// The sticky action bars on the request flow are blurred footers. They used
// `onBrand` (white in both themes) as their tint, so dark mode showed a white
// slab under the buttons. They must use the theme-aware `navTint` instead.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:barangay_flow/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path.startsWith('/api/document-types/')) {
      return {
        'success': true,
        'data': {
          'id': 1,
          'name': 'Barangay Clearance',
          'description': 'Proof of residency for work or school.',
          'requirements': [
            {'label': 'Valid ID'},
          ],
        },
      };
    }
    return {'success': true, 'data': []};
  }
}

Future<AuthSession> _session() async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode({
      'email': 'maria.santos@example.com',
      'role': 'resident',
      'profile': {'full_name': 'Maria Santos'},
    }),
  });
  final session = AuthSession();
  await session.load();
  return session;
}

Widget _app(Brightness brightness, Widget child) => MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(body: child),
    );

Color _barColor(WidgetTester tester) {
  final container = tester.widget<Container>(
    find.byKey(const ValueKey('sticky-action')),
  );
  return container.color!;
}

void main() {
  setUp(clearApiCache);

  for (final brightness in Brightness.values) {
    final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;

    testWidgets('${brightness.name}: requirements footer follows the theme',
        (tester) async {
      await tester.pumpWidget(_app(
        brightness,
        RequirementsScreen(
          api: _FakeApi(),
          docId: 1,
          onNavigate: (v, {docId, requestId, refNo, draftId}) {},
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(_barColor(tester), c.navTint);
      expect(_barColor(tester), isNot(c.onBrand));
    });

    testWidgets('${brightness.name}: form footer follows the theme',
        (tester) async {
      final session = await _session();
      final sync = OfflineSync(session: session, api: _FakeApi.new);
      addTearDown(sync.dispose);

      await tester.pumpWidget(_app(
        brightness,
        RequestFormScreen(
          api: _FakeApi(),
          docId: 1,
          sync: sync,
          onNavigate: (v, {docId, requestId, refNo, draftId}) {},
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(_barColor(tester), c.navTint);
      expect(_barColor(tester), isNot(c.onBrand));
    });
  }

  testWidgets('dark mode never tints a bar with the white onBrand role',
      (tester) async {
    // onBrand means "glyph on a brand fill" — it is white in every theme.
    expect(AppColors.dark.onBrand.computeLuminance(), greaterThan(0.9));
    expect(AppColors.dark.navTint.computeLuminance(), lessThan(0.05));
  });
}
