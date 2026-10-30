// Staff catalog (Phase B): draft → preview → publish, with version history.
//
// The server is the authority on what a schema may contain and on who may
// publish (`catalog.edit` / `catalog.publish`). This screen mirrors those rules
// for convenience only — every save and publish re-validates server-side, and
// the server's field-level `errors` map is rendered against the offending row.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/fetch_cache.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import 'staff_catalog_editor.dart';
import 'staff_chrome.dart';

// ── catalog list ──────────────────────────────────────────
class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.api,
    required this.canEdit,
    required this.canPublish,
  });

  final ApiClient api;

  /// `catalog.edit` — may open the editor and save drafts.
  final bool canEdit;

  /// `catalog.publish` — may take a draft live.
  final bool canPublish;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    // Editors see every type, including draft-only ones. Everyone else sees
    // exactly what residents see.
    final path = widget.canEdit
        ? '/api/admin/document-types'
        : '/api/document-types';
    final res = await fetch(path, () => widget.api.get(path));
    return List<Map<String, dynamic>>.from(res['data'] as List);
  }

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _openEditor({Map<String, dynamic>? existing}) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: CatalogEditor(
          api: widget.api,
          existing: existing,
          canPublish: widget.canPublish,
        ),
      ),
    );
    if (changed == true && mounted) _reload();
  }

  Future<void> _publish(Map<String, dynamic> doc) async {
    final draft = doc['draft'] as Map?;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish this draft?'),
        content: Text(draft == null
            ? 'Publishing makes the current draft live for residents.'
            : 'Version ${draft['version_number']} goes live. Existing requests keep '
                'the terms they were submitted under; only new requests use the '
                'new version.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Publish')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final res = await widget.api
          .post('/api/admin/document-types/${doc['id']}/publish', {});
      invalidateApiCache('/api/document-types');
      invalidateApiCache('/api/admin/document-types');
      if (mounted) {
        _reload();
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${res['message'] ?? 'Published.'}')));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final detail = e.errors.isEmpty
          ? e.message
          : '${e.message} ${e.errors.values.first}';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(detail)));
    }
  }

  Future<void> _versions(Map<String, dynamic> doc) async {
    try {
      final res = await widget.api
          .get('/api/admin/document-types/${doc['id']}/versions');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      final versions =
          List<Map<String, dynamic>>.from(data['versions'] as List? ?? []);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${doc['name']} — versions'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final v in versions.reversed)
                    _VersionRow(version: v),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _toggle(Map<String, dynamic> doc, bool active) async {
    // Inactive types leave the resident catalog; the confirm keeps this
    // deliberate.
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(active ? 'Activate type?' : 'Deactivate type?'),
        content: Text(active
            ? 'Residents will see ${doc['name']} again.'
            : '${doc['name']} will disappear from the resident catalog. Existing '
                'requests are unaffected.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.api
          .patch('/api/document-types/${doc['id']}', {'is_active': active});
      invalidateApiCache('/api/document-types');
      invalidateApiCache('/api/admin/document-types');
      if (mounted) _reload();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 24, staffGutter(context), 30),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Panel(
              title: 'Document catalog',
              child: DelayedLoading(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            );
          }
          if (snap.hasError || !snap.hasData) {
            return Panel(
              title: 'Document catalog',
              child: LoadError(
                message: 'Could not load document types.',
                onRetry: _reload,
              ),
            );
          }
          final docs = snap.data!;
          if (docs.isEmpty) {
            return Panel(
              title: 'Document catalog',
              subtitle: widget.canEdit
                  ? 'Each barangay publishes its own requirements'
                  : 'Read-only — editing needs the catalog permission',
              action: widget.canEdit
                  ? FlowButton(
                      label: 'New type',
                      icon: Icons.add,
                      onTap: () => _openEditor(),
                    )
                  : null,
              // Same sentence as every other genuinely empty list. The
              // read-only hint stays where it belongs — the panel subtitle.
              child: const EmptyState(
                  icon: Icons.folder_open_outlined,
                  text: EmptyCopy.nothingYet),
            );
          }
          return Panel(
            title: 'Document catalog',
            subtitle: widget.canEdit
                ? 'Saving writes a draft; publishing makes it live for new requests'
                : 'Read-only — editing needs the catalog permission',
            action: widget.canEdit
                ? FlowButton(
                    label: 'New type',
                    icon: Icons.add,
                    onTap: () => _openEditor(),
                  )
                : null,
            child: Column(
              children: [
                for (final d in docs)
                  _CatalogRow(
                    doc: d,
                    canEdit: widget.canEdit,
                    canPublish: widget.canPublish,
                    onEdit: () => _openEditor(existing: d),
                    onPublish: () => _publish(d),
                    onVersions: () => _versions(d),
                    onToggle: () => _toggle(d, d['is_active'] == false),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CatalogRow extends StatelessWidget {
  const _CatalogRow({
    required this.doc,
    required this.canEdit,
    required this.canPublish,
    required this.onEdit,
    required this.onPublish,
    required this.onVersions,
    required this.onToggle,
  });

  final Map<String, dynamic> doc;
  final bool canEdit;
  final bool canPublish;
  final VoidCallback onEdit;
  final VoidCallback onPublish;
  final VoidCallback onVersions;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final published = doc['published'] as Map?;
    final draft = doc['draft'] as Map?;
    final inactive = doc['is_active'] == false;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.verified_user_outlined, color: c.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${doc['name']}',
                        style: const TextStyle(
                            fontSize: AppTokens.fsSmall,
                            fontWeight: FontWeight.w700)),
                    if (published != null)
                      _Chip(
                        label: 'Live v${published['version_number']}',
                        color: c.green,
                        background: c.greenSoft,
                      )
                    else
                      _Chip(
                        label: 'Not published',
                        color: c.orange,
                        background: c.orangeSoft,
                      ),
                    if (draft != null)
                      _Chip(
                        label: 'Draft v${draft['version_number']}',
                        color: c.primaryDark,
                        background: c.primarySoft,
                      ),
                    if (inactive)
                      _Chip(
                        label: 'Inactive',
                        color: c.orange,
                        background: c.orangeSoft,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                    '${doc['description'] ?? 'No description'} · Fee: ${doc['fee_note'] ?? '-'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                if (draft != null)
                  Text('Unpublished changes are waiting for review.',
                      style: TextStyle(
                          fontSize: AppTokens.fsMeta, color: c.primaryDark)),
              ],
            ),
          ),
          if (canEdit || canPublish) ...[
            const SizedBox(width: 8),
            Wrap(
              spacing: 4,
              children: [
                if (canEdit)
                  FlowButton(
                      label: draft != null ? 'Edit draft' : 'Edit',
                      ghost: true,
                      onTap: onEdit),
                if (canPublish && draft != null)
                  FlowButton(label: 'Publish', onTap: onPublish),
                if (canEdit)
                  FlowButton(
                      label: 'Versions', ghost: true, onTap: onVersions),
                if (canEdit)
                  FlowButton(
                      label: inactive ? 'Activate' : 'Deactivate',
                      ghost: true,
                      onTap: onToggle),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, required this.background});
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: AppTokens.fsEyebrow,
              fontWeight: FontWeight.w700,
              color: color)),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.version});
  final Map<String, dynamic> version;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final status = '${version['status']}';
    final color = switch (status) {
      'published' => c.green,
      'draft' => c.primaryDark,
      _ => c.muted,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
              status == 'published'
                  ? Icons.check_circle
                  : (status == 'draft'
                      ? Icons.edit_note
                      : Icons.history),
              size: 18,
              color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('v${version['version_number']} · $status',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: color)),
                Text(
                    '${version['name'] ?? ''}'
                    '${version['published_at'] != null ? ' · published ${version['published_at']}' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
