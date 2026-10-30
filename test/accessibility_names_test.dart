// UI phase 10 step 4: every tappable is announced with a name.
//
// An audit of the semantics tree of every mounted screen found two controls a
// screen reader called only "button":
//   - the identity-check screen's AppBar back arrow (an IconButton with no
//     tooltip, so no label reached the semantics tree);
//   - the registration consent checkbox, which is the legally important one —
//     a non-sighted resident was asked to tick an unnamed box.
//
// Everything else already carried a name (Semantics labels on the shell's icon
// buttons, tooltips on the staff menus, text on every text button), so nothing
// else was touched.
//
// The test reads the semantics tree rather than a widget type, so it fails for
// any new unnamed tap target on these screens, whatever widget draws it.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/resident/auth_screens.dart';
import 'package:barangay_flow/screens/resident/verification_screen.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiClient {
  _Api() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/barangays') {
      return {
        'success': true,
        'data': [
          {
            'id': 3,
            'name': 'La Union',
            'slug': 'la-union',
            'city_municipality': 'Cabadbaran City',
            'province': 'Agusan del Norte',
            'psgc_code': '160203018',
            'accepting_registrations': true,
          },
        ],
      };
    }
    return {'success': true, 'data': <String, dynamic>{}};
  }
}

class _TapTarget {
  const _TapTarget(this.label, this.tooltip);
  final String label;
  final String tooltip;

  /// A tooltip is a name too: that is how Material's own icon buttons reach
  /// screen readers.
  bool get named => label.trim().isNotEmpty || tooltip.trim().isNotEmpty;

  @override
  String toString() => 'tappable(label: "$label", tooltip: "$tooltip")';
}

/// Every node in the semantics tree that responds to a tap, in tree order.
List<_TapTarget> _tapTargets(WidgetTester tester) {
  // The semantics tree of the view under test, reached through its render
  // view rather than the deprecated single-view `pipelineOwner` getter.
  final root = tester.binding.renderViews.first.owner!.semanticsOwner!
      .rootSemanticsNode!;
  final out = <_TapTarget>[];
  void walk(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.hasAction(SemanticsAction.tap)) {
      out.add(_TapTarget(data.label, data.tooltip));
    }
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(root);
  return out;
}

Future<void> _mount(WidgetTester tester, Widget child, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(body: child),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clearApiCache();
  });

  testWidgets('the identity-check back button has an accessible name',
      (tester) async {
    // Disposed by hand, not in a tear-down: the framework checks for leaked
    // handles before tear-downs run.
    final semantics = tester.ensureSemantics();

    await _mount(
      tester,
      VerificationScreen(api: _Api(), onBack: () {}),
      const Size(390, 844),
    );

    final targets = _tapTargets(tester);
    expect(targets.where((t) => !t.named), isEmpty,
        reason: 'a tap target was announced without a name: '
            '${targets.where((t) => !t.named).join(', ')}');
    expect(targets.any((t) => t.tooltip == 'Back' || t.label == 'Back'), isTrue,
        reason: 'the back arrow must be announced as "Back"');
    semantics.dispose();
  });

  testWidgets('the consent checkbox has an accessible name', (tester) async {
    // Disposed by hand, not in a tear-down: the framework checks for leaked
    // handles before tear-downs run.
    final semantics = tester.ensureSemantics();

    await _mount(
      tester,
      RegisterScreen(session: AuthSession(api: _Api()), onSwitch: () {}),
      const Size(900, 1800),
    );

    final targets = _tapTargets(tester);
    expect(targets.where((t) => !t.named), isEmpty,
        reason: 'a tap target was announced without a name: '
            '${targets.where((t) => !t.named).join(', ')}');
    // The checkbox itself has to say what it agrees to; the sentence beside
    // it is a separate node and does not travel with it.
    expect(
      targets.any((t) => t.label.toLowerCase().contains('privacy notice')),
      isTrue,
      reason: 'the consent checkbox must name what it agrees to',
    );
    semantics.dispose();
  });
}