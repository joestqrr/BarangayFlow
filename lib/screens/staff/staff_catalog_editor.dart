// The schema editor behind catalog.edit: content, form fields, file slots.
//
// A schema is data, never code (plan §6.1). The editor therefore only ever
// produces a JSON object with `fields` and `attachments`; the server validates
// it and answers with a field-level `errors` map, which is shown here verbatim.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/document_schema.dart';
import '../../api/fetch_cache.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';

/// Field types the server accepts (`services/catalog.FIELD_TYPES`).
const List<String> formFieldTypes = [
  'text',
  'textarea',
  'number',
  'date',
  'select',
  'checkbox',
];

const Map<String, String> formFieldTypeLabels = {
  'text': 'Short text',
  'textarea': 'Long text',
  'number': 'Number',
  'date': 'Date',
  'select': 'Choose one',
  'checkbox': 'Yes / no tick',
};

/// Extensions the upload service understands.
const List<String> kAttachmentExtensions = ['jpg', 'jpeg', 'png', 'pdf'];

int _uidSeq = 0;

/// `Foo Bar!` → `foo_bar`. Only a convenience: the server still rejects a key
/// that is not snake_case.
String slugForKey(String raw) {
  final cleaned = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (cleaned.isEmpty) return '';
  return RegExp(r'^[a-z]').hasMatch(cleaned) ? cleaned : 'f_$cleaned';
}

/// One editable form-field row. Each row owns its controllers, disposed when
/// the row is removed so a deleted question cannot leak into the next one.
class FieldDraft {
  FieldDraft({
    String key = '',
    this.type = 'text',
    String label = '',
    this.required = false,
    String maxLength = '',
    String options = '',
    String help = '',
  })  : uid = ++_uidSeq,
        labelCtl = TextEditingController(text: label),
        keyCtl = TextEditingController(text: key),
        maxLengthCtl = TextEditingController(text: maxLength),
        optionsCtl = TextEditingController(text: options),
        helpCtl = TextEditingController(text: help);

  final int uid;
  String type;
  bool required;
  final TextEditingController labelCtl;
  final TextEditingController keyCtl;
  final TextEditingController maxLengthCtl;
  final TextEditingController optionsCtl;
  final TextEditingController helpCtl;

  factory FieldDraft.fromSchema(DocField f) => FieldDraft(
        key: f.key,
        type: f.type,
        label: f.label,
        required: f.required,
        maxLength: f.maxLength?.toString() ?? '',
        options: f.options.join(', '),
        help: f.helpText ?? '',
      );

  List<String> get optionsList => optionsCtl.text
      .split(',')
      .map((o) => o.trim())
      .where((o) => o.isNotEmpty)
      .toList();

  Map<String, dynamic> toJson() {
    final maxLength = int.tryParse(maxLengthCtl.text.trim());
    final help = helpCtl.text.trim();
    return {
      'key': keyCtl.text.trim(),
      'type': type,
      'label': labelCtl.text.trim(),
      'required': required,
      if (type == 'select') 'options': optionsList,
      if (maxLength != null && (type == 'text' || type == 'textarea'))
        'max_length': maxLength,
      if (help.isNotEmpty) 'help_text': help,
    };
  }

  void dispose() {
    labelCtl.dispose();
    keyCtl.dispose();
    maxLengthCtl.dispose();
    optionsCtl.dispose();
    helpCtl.dispose();
  }
}

/// One editable attachment slot.
class SlotDraft {
  SlotDraft({
    String key = '',
    String label = '',
    this.required = false,
    String maxMb = '',
    List<String> accept = const ['jpg', 'jpeg', 'png', 'pdf'],
  })  : uid = ++_uidSeq,
        keyCtl = TextEditingController(text: key),
        labelCtl = TextEditingController(text: label),
        maxMbCtl = TextEditingController(text: maxMb),
        accept = List<String>.from(accept);

  final int uid;
  bool required;
  List<String> accept;
  final TextEditingController keyCtl;
  final TextEditingController labelCtl;
  final TextEditingController maxMbCtl;

  factory SlotDraft.fromSchema(DocSlot s) => SlotDraft(
        key: s.key,
        label: s.label,
        required: s.required,
        maxMb: s.maxMb?.toString() ?? '',
        accept: s.accept,
      );

  Map<String, dynamic> toJson() {
    final maxMb = int.tryParse(maxMbCtl.text.trim());
    return {
      'key': keyCtl.text.trim(),
      'label': labelCtl.text.trim(),
      'required': required,
      'max_mb': ?maxMb,
      'accept': accept.isEmpty ? kAttachmentExtensions : accept,
    };
  }

  void dispose() {
    keyCtl.dispose();
    labelCtl.dispose();
    maxMbCtl.dispose();
  }
}

class CatalogEditor extends StatefulWidget {
  const CatalogEditor({
    super.key,
    required this.api,
    this.existing,
    required this.canPublish,
  });

  final ApiClient api;

  /// The catalog row being edited; null creates a new document type.
  final Map<String, dynamic>? existing;
  final bool canPublish;

  @override
  State<CatalogEditor> createState() => _CatalogEditorState();
}

class _CatalogEditorState extends State<CatalogEditor> {
  final nameCtl = TextEditingController();
  final descCtl = TextEditingController();
  final feeCtl = TextEditingController();
  final procCtl = TextEditingController();
  final eligibilityCtl = TextEditingController();
  final pickupCtl = TextEditingController();
  final instructionsCtl = TextEditingController();

  final List<FieldDraft> fields = [];
  final List<SlotDraft> slots = [];

  bool busy = false;
  String? error;
  List<String> errorDetails = const [];

  /// Row index → server message, from a `fields[2].key` style error key.
  Map<int, String> fieldRowErrors = {};
  Map<int, String> slotRowErrors = {};

  /// Which version the editor is working from, for the header.
  String origin = 'Nothing published yet';

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing == null) return;
    nameCtl.text = '${existing['name'] ?? ''}';
    // Edit from the draft when one exists (it already carries a copy of the
    // live content), otherwise from what is published.
    final draft = existing['draft'] as Map?;
    final published = existing['published'] as Map?;
    final source = draft ?? published;
    if (source != null) {
      origin = draft != null
          ? 'Editing draft v${draft['version_number']}'
              '${published != null ? ' (from live v${published['version_number']})' : ''}'
          : 'Editing live v${published!['version_number']} — changes go to a new draft';
    }
    descCtl.text = '${source?['description'] ?? ''}';
    feeCtl.text = '${source?['fee_note'] ?? ''}';
    procCtl.text = '${source?['processing_time_note'] ?? ''}';
    eligibilityCtl.text = '${source?['eligibility_note'] ?? ''}';
    pickupCtl.text = '${source?['pickup_note'] ?? ''}';
    instructionsCtl.text = '${source?['instructions'] ?? ''}';
    final schema = DocumentSchema.fromJson(source?['schema']);
    for (final f in schema.fields) {
      fields.add(FieldDraft.fromSchema(f));
    }
    for (final s in schema.slots) {
      slots.add(SlotDraft.fromSchema(s));
    }
  }

  @override
  void dispose() {
    nameCtl.dispose();
    descCtl.dispose();
    feeCtl.dispose();
    procCtl.dispose();
    eligibilityCtl.dispose();
    pickupCtl.dispose();
    instructionsCtl.dispose();
    for (final f in fields) {
      f.dispose();
    }
    for (final s in slots) {
      s.dispose();
    }
    super.dispose();
  }

  /// Blank keys are derived from the label so staff never have to invent
  /// snake_case by hand; an explicit key always wins.
  Map<String, dynamic> _schemaJson() {
    for (final f in fields) {
      if (f.keyCtl.text.trim().isEmpty) {
        f.keyCtl.text = slugForKey(f.labelCtl.text);
      }
    }
    for (final s in slots) {
      if (s.keyCtl.text.trim().isEmpty) {
        s.keyCtl.text = slugForKey(s.labelCtl.text);
      }
    }
    return {
      'version': 1,
      'fields': [for (final f in fields) f.toJson()],
      'attachments': [for (final s in slots) s.toJson()],
    };
  }

  void _addField() => setState(() => fields.add(FieldDraft()));

  void _removeField(int index) {
    final removed = fields.removeAt(index);
    removed.dispose();
    setState(() {});
  }

  void _addSlot() => setState(() => slots.add(SlotDraft()));

  void _removeSlot(int index) {
    final removed = slots.removeAt(index);
    removed.dispose();
    setState(() {});
  }

  Future<void> _save({required bool publish}) async {
    final name = nameCtl.text.trim();
    if (name.isEmpty) {
      setState(() {
        error = 'Name is required.';
        errorDetails = const [];
      });
      return;
    }
    final payload = <String, dynamic>{
      'name': name,
      'description': descCtl.text.trim(),
      'fee_note': feeCtl.text.trim(),
      'processing_time_note': procCtl.text.trim(),
      'eligibility_note': eligibilityCtl.text.trim(),
      'pickup_note': pickupCtl.text.trim(),
      'instructions': instructionsCtl.text.trim(),
      'schema': _schemaJson(),
    };

    setState(() {
      busy = true;
      error = null;
      errorDetails = const [];
      fieldRowErrors = {};
      slotRowErrors = {};
    });
    try {
      int docId;
      final existing = widget.existing;
      if (existing == null) {
        final res = await widget.api.post('/api/document-types', payload);
        docId = (res['data'] as Map)['id'] as int;
      } else {
        docId = existing['id'] as int;
        await widget.api.put('/api/admin/document-types/$docId/draft', payload);
      }
      invalidateApiCache('/api/document-types');
      invalidateApiCache('/api/admin/document-types');

      String message =
          'Draft saved. Residents still see the published version.';
      if (publish) {
        final res = await widget.api
            .post('/api/admin/document-types/$docId/publish', {});
        invalidateApiCache('/api/document-types');
        invalidateApiCache('/api/admin/document-types');
        message = '${res['message'] ?? 'Published.'}';
      }
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.message;
        errorDetails = e.errors.values.toList();
        _applyRowErrors(e.errors);
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _applyRowErrors(Map<String, String> errors) {
    final fieldRe = RegExp(r'^fields\[(\d+)\]');
    final slotRe = RegExp(r'^attachments\[(\d+)\]');
    for (final entry in errors.entries) {
      final fm = fieldRe.firstMatch(entry.key);
      if (fm != null) {
        final index = int.parse(fm.group(1)!);
        if (index < fields.length) fieldRowErrors[index] = entry.value;
        continue;
      }
      final sm = slotRe.firstMatch(entry.key);
      if (sm != null) {
        final index = int.parse(sm.group(1)!);
        if (index < slots.length) slotRowErrors[index] = entry.value;
      }
    }
  }

  Future<void> _preview() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: CatalogPreview(
          name: nameCtl.text.trim().isEmpty ? 'Untitled' : nameCtl.text.trim(),
          description: descCtl.text.trim(),
          fee: feeCtl.text.trim(),
          processing: procCtl.text.trim(),
          pickup: pickupCtl.text.trim(),
          eligibility: eligibilityCtl.text.trim(),
          instructions: instructionsCtl.text.trim(),
          schema: DocumentSchema.fromJson(_schemaJson()),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isNew = widget.existing == null;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isNew ? 'New document type' : 'Edit catalog entry',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(origin,
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta, color: c.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(c, 'Name (what residents see) *'),
                  TextField(controller: nameCtl),
                  const SizedBox(height: 12),
                  _label(c, 'Description'),
                  TextField(controller: descCtl, maxLines: 2),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label(c, 'Fee note'),
                            TextField(
                                controller: feeCtl,
                                decoration: const InputDecoration(
                                    hintText: 'e.g. Free')),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label(c, 'Processing time'),
                            TextField(
                                controller: procCtl,
                                decoration: const InputDecoration(
                                    hintText: 'e.g. 1 business day')),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _label(c, 'Who can request it'),
                  TextField(controller: eligibilityCtl, maxLines: 2),
                  const SizedBox(height: 12),
                  _label(c, 'Pickup note'),
                  TextField(controller: pickupCtl, maxLines: 2),
                  const SizedBox(height: 12),
                  _label(c, 'Instructions'),
                  TextField(controller: instructionsCtl, maxLines: 2),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Text('Form questions',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      Text('${fields.length}',
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta, color: c.muted)),
                      const Spacer(),
                      FlowButton(
                        label: 'Add question',
                        icon: Icons.add,
                        ghost: true,
                        onTap: _addField,
                      ),
                    ],
                  ),
                  if (fields.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                          'No questions yet. Without a “purpose” question the form '
                          'still asks for a free-text purpose, as it did before.',
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta, color: c.muted)),
                    ),
                  for (int i = 0; i < fields.length; i++)
                    _fieldEditor(i, fields[i], fieldRowErrors[i]),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Text('Required files',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      Text('${slots.length}',
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta, color: c.muted)),
                      const Spacer(),
                      FlowButton(
                        label: 'Add file slot',
                        icon: Icons.attach_file,
                        ghost: true,
                        onTap: _addSlot,
                      ),
                    ],
                  ),
                  if (slots.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('No required files for this type.',
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta, color: c.muted)),
                    ),
                  for (int i = 0; i < slots.length; i++)
                    _slotEditor(i, slots[i], slotRowErrors[i]),
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: c.redSoft,
                          borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(error!,
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  fontWeight: FontWeight.w700,
                                  color: c.red)),
                          for (final detail in errorDetails)
                            Text('• $detail',
                                style: TextStyle(
                                    fontSize: AppTokens.fsMeta, color: c.red)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                FlowButton(
                    label: 'Preview',
                    ghost: true,
                    onTap: busy ? null : _preview),
                const Spacer(),
                if (busy)
                  const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                else ...[
                  FlowButton(
                      label: 'Save draft',
                      secondary: true,
                      onTap: () => _save(publish: false)),
                  const SizedBox(width: 8),
                  if (widget.canPublish)
                    FlowButton(
                        label: 'Save & publish',
                        onTap: () => _save(publish: true)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(AppColors c, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(text,
            style: TextStyle(
                fontSize: AppTokens.fsSmall,
                fontWeight: FontWeight.w700,
                color: c.inkSoft)),
      );

  Widget _box(AppColors c, {String? error, required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: error != null ? c.red : c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            child,
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(error,
                    style: TextStyle(fontSize: AppTokens.fsMeta, color: c.red)),
              ),
          ],
        ),
      );

  Widget _fieldEditor(int index, FieldDraft f, String? rowError) {
    final c = AppColors.of(context);
    return _box(
      c,
      error: rowError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('field-label-${f.uid}'),
                  controller: f.labelCtl,
                  decoration: const InputDecoration(
                      labelText: 'Question', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('field-type-${f.uid}'),
                  initialValue: f.type,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Type', isDense: true),
                  style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
                  items: formFieldTypes
                      .map((t) => DropdownMenuItem(
                          value: t, child: Text(formFieldTypeLabels[t]!)))
                      .toList(),
                  onChanged: (v) => setState(() {
                    f.type = v ?? 'text';
                    if (f.type != 'select') f.optionsCtl.text = '';
                    if (f.type != 'text' && f.type != 'textarea') {
                      f.maxLengthCtl.text = '';
                    }
                  }),
                ),
              ),
              IconButton(
                tooltip: 'Remove question',
                onPressed: () => _removeField(index),
                icon: Icon(Icons.delete_outline, color: c.red),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('field-key-${f.uid}'),
                  controller: f.keyCtl,
                  decoration: InputDecoration(
                      labelText: 'Key (blank = from question)',
                      hintText: slugForKey(f.labelCtl.text),
                      isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: ValueKey('field-help-${f.uid}'),
                  controller: f.helpCtl,
                  decoration: const InputDecoration(
                      labelText: 'Helper text (optional)', isDense: true),
                ),
              ),
            ],
          ),
          if (f.type == 'select') ...[
            const SizedBox(height: 8),
            TextField(
              key: ValueKey('field-options-${f.uid}'),
              controller: f.optionsCtl,
              decoration: const InputDecoration(
                  labelText: 'Options, separated by commas',
                  hintText: 'Employment, Scholarship',
                  isDense: true),
            ),
          ],
          if (f.type == 'text' || f.type == 'textarea') ...[
            const SizedBox(height: 8),
            SizedBox(
              width: 200,
              child: TextField(
                key: ValueKey('field-max-${f.uid}'),
                controller: f.maxLengthCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Max characters (optional)', isDense: true),
              ),
            ),
          ],
          Row(
            children: [
              Checkbox(
                value: f.required,
                onChanged: (v) => setState(() => f.required = v == true),
              ),
              const Text('Required',
                  style: TextStyle(fontSize: AppTokens.fsSmall)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _slotEditor(int index, SlotDraft s, String? rowError) {
    final c = AppColors.of(context);
    return _box(
      c,
      error: rowError,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('slot-label-${s.uid}'),
                  controller: s.labelCtl,
                  decoration: const InputDecoration(
                      labelText: 'File to collect', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 120,
                child: TextField(
                  key: ValueKey('slot-max-${s.uid}'),
                  controller: s.maxMbCtl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Max MB', hintText: '5', isDense: true),
                ),
              ),
              IconButton(
                tooltip: 'Remove slot',
                onPressed: () => _removeSlot(index),
                icon: Icon(Icons.delete_outline, color: c.red),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: ValueKey('slot-key-${s.uid}'),
            controller: s.keyCtl,
            decoration: InputDecoration(
                labelText: 'Key (blank = from the label)',
                hintText: slugForKey(s.labelCtl.text),
                isDense: true),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ext in kAttachmentExtensions)
                FilterChip(
                  label: Text(ext.toUpperCase(),
                      style: const TextStyle(fontSize: AppTokens.fsMeta)),
                  selected: s.accept.contains(ext),
                  onSelected: (on) => setState(() {
                    if (on) {
                      if (!s.accept.contains(ext)) s.accept.add(ext);
                    } else {
                      s.accept.remove(ext);
                    }
                  }),
                ),
            ],
          ),
          Row(
            children: [
              Checkbox(
                value: s.required,
                onChanged: (v) => setState(() => s.required = v == true),
              ),
              const Text('Required',
                  style: TextStyle(fontSize: AppTokens.fsSmall)),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the resident will see, rendered from the schema being edited.
class CatalogPreview extends StatelessWidget {
  const CatalogPreview({
    super.key,
    required this.name,
    required this.description,
    required this.fee,
    required this.processing,
    required this.pickup,
    required this.eligibility,
    required this.instructions,
    required this.schema,
  });

  final String name;
  final String description;
  final String fee;
  final String processing;
  final String pickup;
  final String eligibility;
  final String instructions;
  final DocumentSchema schema;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Resident preview',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close)),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800)),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(description,
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall,
                            color: c.muted,
                            height: 1.5)),
                  ],
                  const SizedBox(height: 14),
                  _previewBlock(c, 'Fee', fee.isEmpty ? 'To be confirmed' : fee),
                  _previewBlock(
                      c,
                      'Processing',
                      processing.isEmpty ? 'To be confirmed' : processing),
                  if (pickup.isNotEmpty) _previewBlock(c, 'Pickup', pickup),
                  if (eligibility.isNotEmpty)
                    _previewBlock(c, 'Who can request it', eligibility),
                  if (instructions.isNotEmpty)
                    _previewBlock(c, 'Instructions', instructions),
                  const SizedBox(height: 16),
                  Text('Before you start',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: c.ink)),
                  const SizedBox(height: 6),
                  if (schema.slots.isEmpty)
                    Text('No files to prepare.',
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall, color: c.muted))
                  else
                    for (final slot in schema.slots)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                                slot.required
                                    ? Icons.check_circle_outline
                                    : Icons.add_circle_outline,
                                size: 18,
                                color: slot.required ? c.green : c.muted),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(slot.label,
                                      style: const TextStyle(
                                          fontSize: AppTokens.fsSmall,
                                          fontWeight: FontWeight.w700)),
                                  Text(
                                      '${slot.required ? 'Required' : 'Optional'} · '
                                      '${slot.acceptLabel}'
                                      '${slot.maxMb != null ? ' · up to ${slot.maxMb} MB' : ''}',
                                      style: TextStyle(
                                          fontSize: AppTokens.fsMeta,
                                          color: c.muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 16),
                  Text('Questions',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: c.ink)),
                  const SizedBox(height: 6),
                  if (schema.fields.isEmpty)
                    Text(
                        'A free-text “Purpose of request” is still asked, because '
                        'this schema has no purpose question.',
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall, color: c.muted))
                  else
                    for (final f in schema.fields)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(f.required ? '${f.label} *' : f.label,
                                      style: const TextStyle(
                                          fontSize: AppTokens.fsSmall,
                                          fontWeight: FontWeight.w700)),
                                ),
                                const SizedBox(width: 6),
                                Text(formFieldTypeLabels[f.type] ?? f.type,
                                    style: TextStyle(
                                        fontSize: AppTokens.fsMeta,
                                        color: c.muted)),
                              ],
                            ),
                            if (f.options.isNotEmpty)
                              Text(f.options.join(' · '),
                                  style: TextStyle(
                                      fontSize: AppTokens.fsMeta,
                                      color: c.muted)),
                            if (f.helpText != null)
                              Text(f.helpText!,
                                  style: TextStyle(
                                      fontSize: AppTokens.fsMeta,
                                      color: c.muted)),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewBlock(AppColors c, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(label,
                  style:
                      TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}