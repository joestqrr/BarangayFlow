// Resident Home — live data: greeting from session, doc cards from
// GET /api/document-types, banner from GET /api/requests.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';
import '../../widgets/service_illustration.dart';
import 'resident_app.dart';

const _terminal = {'Completed', 'Rejected', 'Cancelled'};

class ResidentHome extends StatefulWidget {
  const ResidentHome({
    super.key,
    required this.session,
    required this.api,
    required this.onNavigate,
  });
  final AuthSession session;
  final ApiClient api;
  final ResidentNav onNavigate;

  @override
  State<ResidentHome> createState() => _ResidentHomeState();
}

class _ResidentHomeState extends State<ResidentHome> {
  late Future<_HomeData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_HomeData> _load() async {
    final typesRes =
        await widget.api.get('/api/document-types') as Map<String, dynamic>;
    final reqRes = await widget.api
        .get('/api/requests', query: {'per_page': '5'}) as Map<String, dynamic>;
    final types = List<Map<String, dynamic>>.from(typesRes['data'] as List);
    final items = List<Map<String, dynamic>>.from(
        (reqRes['data'] as Map)['items'] as List);
    Map<String, dynamic>? outstanding;
    for (final item in items) {
      if (!_terminal.contains(item['status'])) {
        outstanding = item;
        break;
      }
    }
    return _HomeData(types, outstanding);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            onNotifications: () => widget.onNavigate('notifications')),
        Expanded(
          child: FutureBuilder<_HomeData>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError || !snap.hasData) {
                final message = snap.error is ApiException
                    ? (snap.error as ApiException).message
                    : 'Could not load. Check the API connection.';
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: message,
                    onRetry: () => setState(() => _future = _load()),
                  ),
                );
              }
              return _content(snap.data!);
            },
          ),
        ),
      ],
    );
  }

  Widget _content(_HomeData data) {
    final firstName = widget.session.displayName;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: SoftRise(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Eyebrow('Good morning'),
                      Text('Hi, $firstName',
                          style: const TextStyle(
                              fontSize: 25, fontWeight: FontWeight.w800)),
                      const Text('Let\u2019s get things done with ease.',
                          style: TextStyle(
                              fontSize: 13, color: AppTokens.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _avatar(_initials()),
              ],
            ),
            const SizedBox(height: 14),
            _hero(data.types),
            const SizedBox(height: 14),
            if (data.outstanding != null) _banner(data.outstanding!),
            const SizedBox(height: 18),
            const Text('Request a document',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const Text('Choose a document to get started',
                style: TextStyle(fontSize: 12, color: AppTokens.muted)),
            const SizedBox(height: 12),
            for (final doc in data.types) _docCard(doc),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1EFFF),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Row(
                children: [
                  Icon(Icons.help_outline, color: AppTokens.primary),
                  SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Need help?',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        Text('See pickup guidelines and frequently asked questions.',
                            style: TextStyle(
                                fontSize: 11, color: AppTokens.muted)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppTokens.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _initials() {
    final name =
        widget.session.profile?['full_name'] as String? ?? '';
    if (name.isEmpty) return 'R';
    final parts = name.split(' ');
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }

  Widget _avatar(String initials) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFFE3E0FF),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
      ),
      alignment: Alignment.center,
      child: Text(initials,
          style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppTokens.primaryDark)),
    );
  }

  Widget _hero(List<Map<String, dynamic>> types) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTokens.primary,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTokens.primary.withValues(alpha: 0.2),
            blurRadius: 30,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt,
                          size: 14, color: Color(0xFFFFD4A6)),
                      SizedBox(width: 4),
                      Text('Quick & easy',
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                    'Barangay services, right at your fingertips.',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.2)),
                const SizedBox(height: 6),
                const Text(
                    'Request, track, and pick up without the long wait.',
                    style: TextStyle(
                        fontSize: 10,
                        color: Color(0xB8FFFFFF),
                        height: 1.4)),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: types.isEmpty
                      ? null
                      : () => widget.onNavigate('requirements',
                          docId: types.first['id'] as int),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB28E),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Start a request',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF5D2B14))),
                        SizedBox(width: 5),
                        Icon(Icons.arrow_forward,
                            size: 14, color: Color(0xFF5D2B14)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const ServiceIllustration(),
        ],
      ),
    );
  }

  Widget _banner(Map<String, dynamic> item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: () => widget.onNavigate('detail',
            requestId: item['id'] as int),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppTokens.primaryDark.withValues(alpha: 0.08),
                blurRadius: 24,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTokens.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.schedule,
                    color: AppTokens.accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('1 request in progress',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    Text(
                        '${item['document_type']} \u00b7 ${item['status']}',
                        style: const TextStyle(
                            fontSize: 11, color: AppTokens.muted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppTokens.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _docCard(Map<String, dynamic> doc) {
    return GestureDetector(
      onTap: () =>
          widget.onNavigate('requirements', docId: doc['id'] as int),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          boxShadow: [
            BoxShadow(
              color: AppTokens.primaryDark.withValues(alpha: 0.07),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppTokens.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.verified_user_outlined,
                  color: AppTokens.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${doc['name']}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700)),
                  Text('${doc['description'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11, color: AppTokens.muted)),
                  const SizedBox(height: 8),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text('View requirements',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTokens.primary)),
                      ),
                      SizedBox(width: 3),
                      Icon(Icons.arrow_forward,
                          size: 14, color: AppTokens.primary),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeData {
  _HomeData(this.types, this.outstanding);
  final List<Map<String, dynamic>> types;
  final Map<String, dynamic>? outstanding;
}
