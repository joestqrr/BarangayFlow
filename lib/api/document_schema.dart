// Client-side mirror of the server's document-type schema (Phase B).
//
// The backend is authoritative: `services/catalog.py` validates every answer
// and every upload again, and publishes only schemas it accepts. Everything
// here exists so the resident form can render the right inputs and show a
// field-level message before a round trip — never to relax a server rule.
//
// Unknown keys from a newer server are ignored rather than fatal, so an old
// build still renders the fields it understands.
import 'dart:convert';

/// Field types the server accepts (`docs/multi-barangay-and-verification-plan.md`
/// §6.1). Kept as strings so an unknown type degrades to a text input.
class DocField {
  const DocField({
    required this.key,
    required this.type,
    required this.label,
    this.required = false,
    this.options = const [],
    this.maxLength,
    this.helpText,
  });

  final String key;

  /// One of `text`, `textarea`, `number`, `date`, `select`, `checkbox`.
  final String type;
  final String label;
  final bool required;
  final List<String> options;
  final int? maxLength;
  final String? helpText;

  bool get isCheckbox => type == 'checkbox';
  bool get isSelect => type == 'select';
  bool get isDate => type == 'date';
  bool get isNumber => type == 'number';
  bool get isText => type == 'text' || type == 'textarea';
  bool get isLongText => type == 'textarea';

  static DocField? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final key = '${raw['key'] ?? ''}'.trim();
    final type = '${raw['type'] ?? ''}'.trim();
    if (key.isEmpty || type.isEmpty) return null;
    final label = '${raw['label'] ?? ''}'.trim();
    final options = <String>[];
    final rawOptions = raw['options'];
    if (rawOptions is List) {
      for (final o in rawOptions) {
        final text = '$o'.trim();
        if (text.isNotEmpty) options.add(text);
      }
    }
    final rawMax = raw['max_length'];
    final help = '${raw['help_text'] ?? ''}'.trim();
    return DocField(
      key: key,
      type: type,
      label: label.isEmpty ? key : label,
      required: raw['required'] == true,
      options: options,
      maxLength: rawMax is num ? rawMax.toInt() : null,
      helpText: help.isEmpty ? null : help,
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'type': type,
        'label': label,
        'required': required,
        if (isSelect) 'options': options,
        if (maxLength != null && isText) 'max_length': maxLength,
        if (helpText != null) 'help_text': helpText,
      };
}

/// An attachment slot: one required (or optional) file, addressed by [key].
class DocSlot {
  const DocSlot({
    required this.key,
    required this.label,
    this.required = false,
    this.maxMb,
    this.accept = const ['jpg', 'jpeg', 'png', 'pdf'],
  });

  final String key;
  final String label;
  final bool required;
  final int? maxMb;
  final List<String> accept;

  /// Picker extensions. `jpeg` is folded into `jpg` for the file dialog.
  List<String> get pickerExtensions {
    final out = <String>[];
    for (final ext in accept.isEmpty ? const ['jpg', 'png', 'pdf'] : accept) {
      final clean = ext.toLowerCase().replaceAll('.', '');
      if (clean == 'jpeg') {
        if (!out.contains('jpg')) out.add('jpg');
        continue;
      }
      if (!out.contains(clean)) out.add(clean);
    }
    return out;
  }

  String get acceptLabel =>
      pickerExtensions.map((e) => e.toUpperCase()).join(', ');

  static DocSlot? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final key = '${raw['key'] ?? ''}'.trim();
    if (key.isEmpty) return null;
    final label = '${raw['label'] ?? ''}'.trim();
    final rawAccept = raw['accept'];
    final accept = <String>[];
    if (rawAccept is List) {
      for (final a in rawAccept) {
        final text = '$a'.toLowerCase().trim().replaceAll('.', '');
        if (text.isNotEmpty) accept.add(text);
      }
    }
    final rawMb = raw['max_mb'];
    return DocSlot(
      key: key,
      label: label.isEmpty ? key : label,
      required: raw['required'] == true,
      maxMb: rawMb is num ? rawMb.toInt() : null,
      accept: accept.isEmpty ? const ['jpg', 'jpeg', 'png', 'pdf'] : accept,
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'label': label,
        'required': required,
        if (maxMb != null) 'max_mb': maxMb,
        'accept': accept,
      };
}

/// A published document schema: what to ask, and which files to collect.
class DocumentSchema {
  const DocumentSchema({
    this.version = 1,
    this.fields = const [],
    this.slots = const [],
  });

  static const DocumentSchema empty = DocumentSchema();

  final int version;
  final List<DocField> fields;
  final List<DocSlot> slots;

  /// The published version's own label (`purpose` is what the server copies
  /// into the legacy column, so the form does not ask twice).
  DocField? get purposeField {
    for (final f in fields) {
      if (f.key == 'purpose') return f;
    }
    return null;
  }

  bool get hasPurposeField => purposeField != null;

  DocSlot? slot(String key) {
    for (final s in slots) {
      if (s.key == key) return s;
    }
    return null;
  }

  static DocumentSchema fromJson(dynamic raw) {
    if (raw == null) return empty;
    Map? map;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) map = decoded;
      } catch (_) {
        return empty;
      }
    } else if (raw is Map) {
      map = raw;
    }
    if (map == null) return empty;

    final fields = <DocField>[];
    final rawFields = map['fields'];
    if (rawFields is List) {
      for (final f in rawFields) {
        final parsed = DocField.tryParse(f);
        if (parsed != null) fields.add(parsed);
      }
    }
    final slots = <DocSlot>[];
    final rawSlots = map['attachments'];
    if (rawSlots is List) {
      for (final s in rawSlots) {
        final parsed = DocSlot.tryParse(s);
        if (parsed != null) slots.add(parsed);
      }
    }
    final rawVersion = map['version'];
    return DocumentSchema(
      version: rawVersion is num ? rawVersion.toInt() : 1,
      fields: fields,
      slots: slots,
    );
  }

  /// Pulls the schema out of a `GET /api/document-types/{id}` payload. The
  /// server sends it verbatim, so this is the only place that shape is known.
  static DocumentSchema fromDocumentType(Map<String, dynamic> doc) =>
      fromJson(doc['schema']);

  /// UX-only validation, mirroring `services/catalog.validate_form_data`.
  /// Returns `{fieldKey: message}`; an empty map means "worth submitting".
  Map<String, String> validateAnswers(Map<String, dynamic> answers) {
    final errors = <String, String>{};
    for (final f in fields) {
      final value = answers[f.key];
      if (f.isCheckbox) {
        if (f.required && value != true) {
          errors[f.key] = 'Please tick ${f.label.toLowerCase()}.';
        }
        continue;
      }
      final text = value is String ? value.trim() : value;
      final blank = text == null || (text is String && text.isEmpty);
      if (blank) {
        if (f.required) errors[f.key] = '${f.label} is required.';
        continue;
      }
      if (f.isSelect) {
        if (!f.options.contains('$text')) {
          errors[f.key] = 'Choose one of the listed options.';
        }
      } else if (f.isNumber) {
        if (text is num) continue;
        if (double.tryParse('$text') == null) {
          errors[f.key] = 'Must be a number.';
        }
      } else if (f.isDate) {
        if (!_isIsoDate('$text')) {
          errors[f.key] = 'Use the date format YYYY-MM-DD.';
        }
      } else {
        final limit = f.maxLength;
        if (limit != null && '$text'.length > limit) {
          errors[f.key] = 'Must be at most $limit characters.';
        }
      }
    }
    return errors;
  }

  /// Drops blank answers so an optional field is simply absent, exactly like
  /// the server's cleaned payload.
  static Map<String, dynamic> cleanAnswers(
      DocumentSchema schema, Map<String, dynamic> answers) {
    final out = <String, dynamic>{};
    for (final f in schema.fields) {
      final value = answers[f.key];
      if (value == null) continue;
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isEmpty) continue;
        out[f.key] = trimmed;
      } else {
        out[f.key] = value;
      }
    }
    return out;
  }

  static bool _isIsoDate(String raw) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (m == null) return false;
    final year = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    final day = int.parse(m.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return false;
    final d = DateTime(year, month, day);
    return d.year == year && d.month == month && d.day == day;
  }
}