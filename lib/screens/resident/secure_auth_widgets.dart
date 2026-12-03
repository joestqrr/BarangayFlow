// Shared widgets for the IT 107 secure auth screens.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/secure_auth.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/recaptcha.dart';

/// Hyphenates a numeric government ID as it is typed, in the groups the
/// issuer prints: `[4, 4, 4, 4]` turns `1234567890123456` into
/// `1234-5678-9012-3456`.
///
/// Every edit is rebuilt from the digits alone, so pasted numbers and a
/// backspace over a hyphen both land on the same well-formed string. The
/// caret goes to the end: these numbers are short and typed left to right,
/// and chasing a mid-string caret through re-grouping is worse than the jump.
class GroupedIdFormatter extends TextInputFormatter {
  GroupedIdFormatter(this.groups) : assert(groups.isNotEmpty);

  final List<int> groups;

  int get _length => groups.fold(0, (sum, group) => sum + group);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final capped =
        digits.length > _length ? digits.substring(0, _length) : digits;
    final buffer = StringBuffer();
    var index = 0;
    for (var group = 0; group < groups.length && index < capped.length; group++) {
      if (group > 0) buffer.write('-');
      final end = index + groups[group] > capped.length
          ? capped.length
          : index + groups[group];
      buffer.write(capped.substring(index, end));
      index = end;
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Uppercases as the resident types — LTO and passport numbers are printed in
/// capitals, and a lowercase letter is otherwise the only difference between
/// an accepted and a rejected card.
class UpperCaseTextFormatter extends TextInputFormatter {
  const UpperCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text.toUpperCase();
    if (text == newValue.text) return newValue;
    return newValue.copyWith(
      text: text,
      selection: newValue.selection,
      composing: TextRange.empty,
    );
  }
}

/// A short horizontal shake, played once per [trigger] change.
///
/// This is the "something is wrong here" signal that replaces a red card above
/// the button: the field itself moves, so the eye lands on the control that
/// needs fixing. Motion is decorative feedback, so it is skipped entirely when
/// the platform asks for reduced motion (MOT-8 / A11Y-11) — the red outline and
/// the message still carry the meaning.
class ShakeOnError extends StatefulWidget {
  const ShakeOnError({super.key, required this.trigger, required this.child});

  /// Changes to this value play the animation; the initial value never does.
  final int trigger;
  final Widget child;

  @override
  State<ShakeOnError> createState() => _ShakeOnErrorState();
}

class _ShakeOnErrorState extends State<ShakeOnError>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  late final Animation<double> _offset = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 1),
    TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 8.0, end: -5.0), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -5.0, end: 3.0), weight: 2),
    TweenSequenceItem(tween: Tween(begin: 3.0, end: 0.0), weight: 1),
  ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  @override
  void didUpdateWidget(ShakeOnError old) {
    super.didUpdateWidget(old);
    if (widget.trigger == old.trigger) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _offset,
      builder: (context, child) => Transform.translate(
        offset: Offset(_offset.value, 0),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// The red outline an invalid field draws.
///
/// The theme sets `BorderSide.none` on the enabled border, and Flutter falls
/// back to that same transparent border when `errorBorder` is unset — an
/// invalid field would otherwise show nothing but its message. Every auth input
/// therefore states its error border explicitly.
InputBorder authErrorBorder(AppColors c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c.red, width: 1.4),
    );

/// Label + input, with the label above the box (handout 3.3) and the error
/// directly under that field.
///
/// Errors are shown on the field itself — a red outline plus a short shake —
/// rather than as an extra card above the button. The message still appears as
/// the field's own helper line, because colour alone never carries meaning
/// (A11Y-3); it is part of the field, not a second error surface.
///
/// Live rules run through [validator] with [autovalidateMode], so a mistyped
/// value is flagged while it is being typed instead of only on submit. A
/// server rejection arrives as [errorText] and disappears the moment the
/// resident edits the value that caused it (FRM-7).
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.required = false,
    this.optional = false,
    this.errorText,
    this.helperText,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.obscure = false,
    this.suffix,
    this.onChanged,
    this.onTap,
    this.readOnly = false,
    this.maxLength,
    this.inputFormatters,
    this.validator,
    this.autovalidateMode = AutovalidateMode.disabled,
    this.invalid = false,
    this.errorSignal = 0,
    this.trailing,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool required;
  final bool optional;
  final String? errorText;
  final String? helperText;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool obscure;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;

  /// The field's own rule, checked as it is typed. Null leaves the field
  /// unvalidated on the client; the server still checks every value.
  final FormFieldValidator<String>? validator;

  /// When the live rule runs. The auth forms use
  /// [AutovalidateMode.onUserInteraction] so the message appears while typing.
  final AutovalidateMode autovalidateMode;

  /// Marks the field red with no message of its own.
  ///
  /// A rejected sign-in deliberately does not say which of the two boxes was
  /// wrong (TRU-3), so both are outlined while one of them carries the shared
  /// message. Without this the other would look accepted.
  final bool invalid;

  /// Bump this to play the shake again when the same message is repeated.
  ///
  /// A second identical failure changes no text, so nothing would move and the
  /// screen would look unresponsive. Only fields already showing a problem
  /// react.
  final int errorSignal;

  /// A link that belongs to this field, drawn under the input.
  ///
  /// It lives inside the field's own column on purpose. As a sibling in the
  /// form it picked up the field's 14px bottom padding plus the button's 44px
  /// tap height, which opened a gap that read as a new section rather than as
  /// part of the password box; here it uses the same 7px rhythm as the label.
  final Widget? trailing;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  /// Space between an input and the link that belongs to it.
  ///
  /// The link's own vertical padding provides the visible gap, so this stays
  /// zero: adding both is what made the gap read as a new section.
  static const double _trailingGap = 0;

  /// The value the server rejected, so its message survives until the resident
  /// starts fixing it — and no longer than that.
  String? _rejectedValue;

  /// The live rule's last verdict, so a newly appearing problem shakes once
  /// rather than on every keystroke that leaves it unsolved.
  String? _localError;

  /// Bumped whenever an error starts being shown; [ShakeOnError] watches it.
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
    if (widget.errorText != null) {
      _rejectedValue = widget.controller.text;
      // A server error that is already present when the field is first built
      // (a 422 reopening an earlier step) still has to be felt, and no
      // transition fires for a value that was never absent.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _shake += 1);
      });
    }
  }

  @override
  void didUpdateWidget(AuthField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
    if (widget.errorText != old.errorText) {
      if (widget.errorText == null) {
        _rejectedValue = null;
      } else {
        _rejectedValue = widget.controller.text;
        _shake += 1;
      }
    } else if (widget.errorSignal != old.errorSignal && widget.errorText != null) {
      // The same rejection, submitted again: nothing changed on screen, so the
      // movement is the only signal that the press registered.
      _shake += 1;
    } else if (widget.invalid && !old.invalid) {
      // A field marked red without a message of its own (the username beside a
      // rejected password) still has to move.
      _shake += 1;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  /// The text changed, so the rejected message (if any) may now be stale and
  /// the decoration has to be rebuilt to drop it.
  void _onText() {
    if (!mounted) return;
    setState(() {});
  }

  /// The server message, while it still describes what is in the box.
  String? get _serverError => widget.errorText != null &&
          widget.controller.text == _rejectedValue
      ? widget.errorText
      : null;

  /// Runs the field's own rule and shakes the first time it starts failing.
  ///
  /// A validator runs inside `FormField.build`, so the shake is scheduled for
  /// after that frame instead of calling `setState` mid-build.
  String? _validate(String? value) {
    final message = widget.validator?.call(value);
    if (message != _localError) {
      _localError = message;
      if (message != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _shake += 1);
        });
      }
    }
    return message;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // A field is red when either surface has something to say: its own rule,
    // the server's message, or the form marking it without a message.
    final invalid = _serverError != null || widget.invalid;
    // A trailing link carries its own tap-target padding, so the field gives up
    // its bottom gap when one is present. The two together are what put 33px
    // between the link text and the next field.
    return Padding(
      padding: EdgeInsets.only(bottom: widget.trailing == null ? 14 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldLabel(
            label: widget.label,
            required: widget.required,
            optional: widget.optional,
          ),
          const SizedBox(height: 7),
          ShakeOnError(
            trigger: _shake,
            child: TextFormField(
              controller: widget.controller,
              keyboardType: widget.keyboardType,
              textCapitalization: widget.textCapitalization,
              obscureText: widget.obscure,
              readOnly: widget.readOnly,
              onChanged: widget.onChanged,
              onTap: widget.onTap,
              maxLength: widget.maxLength,
              inputFormatters: widget.inputFormatters,
              validator: widget.validator == null ? null : _validate,
              autovalidateMode: widget.autovalidateMode,
              decoration: InputDecoration(
                hintText: widget.hint,
                errorText: _serverError,
                // Server-side validation explains what to fix in a full
                // sentence; one ellipsized line hides the actionable half.
                errorMaxLines: 4,
                errorBorder: authErrorBorder(c),
                focusedErrorBorder: authErrorBorder(c),
                // The outline, for the one case that has no message of its own.
                enabledBorder:
                    invalid ? authErrorBorder(c) : null,
                focusedBorder:
                    invalid ? authErrorBorder(c) : null,
                helperText: widget.helperText,
                helperMaxLines: 4,
                counterText: '',
                suffixIcon: widget.suffix,
              ),
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(height: _trailingGap),
            Align(
              alignment: Alignment.centerRight,
              child: widget.trailing,
            ),
          ],
        ],
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel({
    super.key,
    required this.label,
    this.required = false,
    this.optional = false,
  });

  final String label;
  final bool required;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: AppTokens.fsSmall,
          fontWeight: FontWeight.w700,
          color: c.inkSoft,
          fontFamily: DefaultTextStyle.of(context).style.fontFamily,
        ),
        children: [
          TextSpan(text: label),
          if (required)
            TextSpan(
              text: ' *',
              style: TextStyle(color: c.red, fontWeight: FontWeight.w800),
            ),
          if (optional)
            // Muted, not red: red is this form's error colour, so an "optional"
            // tag painted in it read as a problem with the field.
            TextSpan(
              text: '  optional',
              style: TextStyle(color: c.muted, fontWeight: FontWeight.w400),
            ),
        ],
      ),
    );
  }
}

class AuthDropdown extends StatefulWidget {
  const AuthDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.errorText,
    this.required = false,
    this.optional = false,
    this.hint = 'Select an option',
    this.validator,
    this.autovalidateMode = AutovalidateMode.disabled,
  });

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;
  final String? errorText;
  final bool required;
  final bool optional;
  final String hint;

  /// The picker's own rule, e.g. "select your barangay". Null leaves the
  /// choice to the server's check.
  final FormFieldValidator<String>? validator;
  final AutovalidateMode autovalidateMode;

  @override
  State<AuthDropdown> createState() => _AuthDropdownState();
}

class _AuthDropdownState extends State<AuthDropdown> {
  /// The server message last reported, so a repeat is not mistaken for news.
  String? _serverErrorSeen;

  /// The live rule's last verdict.
  String? _localError;

  int _shake = 0;

  /// The choice the server rejected. The message stays until the resident
  /// picks something else, so a rejected value stops looking rejected the
  /// moment it is replaced (FRM-7).
  String? _rejectedValue;

  @override
  void initState() {
    super.initState();
    _serverErrorSeen = widget.errorText;
    if (_serverErrorSeen != null) {
      _rejectedValue = widget.value;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _shake += 1);
      });
    }
  }

  @override
  void didUpdateWidget(AuthDropdown old) {
    super.didUpdateWidget(old);
    if (widget.errorText != _serverErrorSeen) {
      _serverErrorSeen = widget.errorText;
      if (widget.errorText != null) {
        _rejectedValue = widget.value;
        _shake += 1;
      } else {
        _rejectedValue = null;
      }
    }
  }

  /// The server message, while it still describes the current choice.
  String? get _serverError =>
      widget.errorText != null && widget.value == _rejectedValue
          ? widget.errorText
          : null;

  String? _validate(String? value) {
    final message = widget.validator?.call(value);
    if (message != _localError) {
      _localError = message;
      if (message != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _shake += 1);
        });
      }
    }
    return message;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final selected =
        widget.options.contains(widget.value) ? widget.value : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldLabel(
            label: widget.label,
            required: widget.required,
            optional: widget.optional,
          ),
          const SizedBox(height: 7),
          ShakeOnError(
            trigger: _shake,
            child: DropdownButtonFormField<String>(
              initialValue: selected,
              isExpanded: true,
              decoration: InputDecoration(
                hintText: widget.hint,
                errorText: _serverError,
                errorMaxLines: 4,
                errorBorder: authErrorBorder(c),
                focusedErrorBorder: authErrorBorder(c),
              ),
              items: [
                for (final option in widget.options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(option),
                  ),
              ],
              onChanged: widget.onChanged,
              validator: widget.validator == null ? null : _validate,
              autovalidateMode: widget.autovalidateMode,
            ),
          ),
        ],
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.redSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: c.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red),
            ),
          ),
        ],
      ),
    );
  }
}

class SuccessBanner extends StatelessWidget {
  const SuccessBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.greenSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline, color: c.green, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.green),
            ),
          ),
        ],
      ),
    );
  }
}

/// Which password rules [password] currently satisfies.
///
/// Mirrors the server's `password_classes` + length rule, so the checklist below
/// the field and the rule that actually accepts the password agree. That means
/// matching Python's definitions rather than ASCII ones: `ch.isalnum()` counts
/// `ü` and `ñ` as letters, so an accented password with no real symbol is
/// rejected by the server and must be shown here as missing a symbol too.
///
/// Where the two could still differ it is only in the stricter direction. The
/// server's `isdigit()` also accepts exotic number forms (superscript `²`),
/// which [hasDigit] does not; a password that trips this is refused here and
/// would have passed there, never the reverse.
class PasswordRules {
  const PasswordRules({
    required this.length,
    required this.minLength,
    required this.hasUpper,
    required this.hasLower,
    required this.hasDigit,
    required this.hasSymbol,
  });

  factory PasswordRules.of(String password, int minLength) => PasswordRules(
        // Code points, matching Python's `len()`. Dart's String.length counts
        // UTF-16 units, so an emoji would read as two characters here and one
        // on the server — enough to accept a password the server then refuses.
        length: password.runes.length,
        minLength: minLength,
        hasUpper: _upper.hasMatch(password),
        hasLower: _lower.hasMatch(password),
        hasDigit: _digit.hasMatch(password),
        // `not ch.isalnum()`: anything that is neither a letter nor a number.
        // The Unicode classes matter — `[^A-Za-z0-9]` would treat "ü" as a
        // symbol and tell the resident a password the server rejects is fine.
        hasSymbol: _symbol.hasMatch(password),
      );

  static final RegExp _upper = RegExp(r'\p{Lu}', unicode: true);
  static final RegExp _lower = RegExp(r'\p{Ll}', unicode: true);
  static final RegExp _digit = RegExp(r'\p{Nd}', unicode: true);
  static final RegExp _symbol = RegExp(r'[^\p{L}\p{N}]', unicode: true);

  final int length;
  final int minLength;
  final bool hasUpper;
  final bool hasLower;
  final bool hasDigit;
  final bool hasSymbol;

  bool get longEnough => length >= minLength;

  /// The field-level message, or null when this password passes.
  ///
  /// Deliberately names the missing classes instead of the server's combined
  /// "add uppercase, lowercase, a number and a symbol": a resident who already
  /// typed a symbol should not be told to add one. The wording matches the
  /// checklist under the field, so the two read as one rule.
  String? get error {
    if (length == 0) return 'Password is required.';
    if (!longEnough) {
      return 'Password must be at least $minLength characters.';
    }
    final missing = <String>[
      if (!hasUpper) 'an uppercase letter',
      if (!hasLower) 'a lowercase letter',
      if (!hasDigit) 'a number',
      if (!hasSymbol) 'a special character',
    ];
    if (missing.isEmpty) return null;
    if (missing.length == 1) return 'Add ${missing.first}.';
    final last = missing.removeLast();
    return 'Add ${missing.join(', ')} and $last.';
  }
}

/// The list of rules a password must meet, ticked as they are met.
///
/// This replaces the old strength bar, which said only "Weak" and left the
/// resident guessing which rule they had missed — the length requirement was
/// the only one ever named.
class PasswordRequirementList extends StatelessWidget {
  const PasswordRequirementList({
    super.key,
    required this.password,
    required this.minLength,
  });

  final String password;
  final int minLength;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final rules = PasswordRules.of(password, minLength);
    final items = <(bool, String)>[
      (rules.longEnough, 'At least $minLength characters'),
      (rules.hasUpper, 'One uppercase letter (A–Z)'),
      (rules.hasLower, 'One lowercase letter (a–z)'),
      (rules.hasDigit, 'One number (0–9)'),
      (rules.hasSymbol, 'One special character (!@#\$…)'),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (met, label) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    met ? Icons.check_circle : Icons.circle_outlined,
                    size: 14,
                    color: met ? c.green : c.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: AppTokens.fsMeta,
                        // Met rules stay readable but quiet; unmet ones are the
                        // actionable part, so they keep full contrast.
                        color: met ? c.muted : c.inkSoft,
                        fontWeight: met ? FontWeight.w400 : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class CaptchaSection extends StatefulWidget {
  const CaptchaSection({
    super.key,
    required this.config,
    required this.baseUrl,
    required this.onToken,
    this.errorText,
    this.resetSignal = 0,
  });

  final SecureConfig config;
  final String baseUrl;
  final ValueChanged<String?> onToken;
  final String? errorText;

  /// Bump this to clear the tick automatically.
  ///
  /// The token is single-use: the server has already spent it, so keeping
  /// "Verified" on screen after a failed submit would be a lie and the next
  /// attempt would be refused. The sign-in form therefore resets the box itself
  /// whenever a request comes back failed, instead of asking the resident to
  /// find and press Reset.
  final int resetSignal;

  @override
  State<CaptchaSection> createState() => _CaptchaSectionState();
}

class _CaptchaSectionState extends State<CaptchaSection> {
  bool _checked = false;
  bool _verified = false;
  bool _opening = false;
  String? _lastError;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    _lastError = widget.errorText;
  }

  @override
  void didUpdateWidget(CaptchaSection old) {
    super.didUpdateWidget(old);
    if (widget.resetSignal != old.resetSignal) _syncResetSignal();
    if (widget.errorText != _lastError) {
      _lastError = widget.errorText;
      if (widget.errorText != null) _shake += 1;
    }
  }

  /// Clears the solved state when the parent reports the token has been spent.
  ///
  /// Purely local: the parent clears its own copy of the token at the same
  /// moment it bumps [CaptchaSection.resetSignal], and calling `onToken` from
  /// here would reach back into a rebuild that is already in progress.
  void _syncResetSignal() {
    _verified = false;
    _checked = false;
  }

  /// The token is spent, so the box goes back to its unsolved state and the
  /// caller is told there is no token any more.
  void _reset() {
    setState(() {
      _verified = false;
      _checked = false;
    });
    widget.onToken(null);
  }

  /// Google's widget grows from a 78px checkbox to a ~520px image grid. Rather
  /// than let that happen inside the sign-in column (where it was clipped),
  /// the challenge is solved in a fixed-size dialog: it always has room, and
  /// the form layout never jumps.
  Future<void> _openChallenge() async {
    if (_opening) return;
    setState(() => _opening = true);
    String? token;
    try {
      token = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          final maxHeight = MediaQuery.of(dialogContext).size.height - 140;
          return Dialog(
            insetPadding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Confirm you are not a robot',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'The check is run by Google. Your answer is verified on '
                      'the server.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.of(dialogContext).muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: SingleChildScrollView(
                        child: SizedBox(
                          height: maxHeight.clamp(320.0, 560.0),
                          child: RecaptchaBox(
                            siteKey: widget.config.recaptchaSiteKey,
                            baseUrl: widget.baseUrl,
                            onToken: (value) {
                              if (value != null && value.isNotEmpty) {
                                Navigator.of(dialogContext).pop(value);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    if (!mounted) return;
    if (token != null && token.isNotEmpty) {
      setState(() => _verified = true);
      widget.onToken(token);
    }
  }

  Widget _realCaptcha(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.errorText == null ? c.border : c.red,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Icon(
            _verified ? Icons.verified_user : Icons.smart_toy_outlined,
            size: 20,
            color: _verified ? c.green : c.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _verified
                  ? 'Verified — you are not a robot.'
                  : "I'm not a robot",
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_verified)
            TextButton(onPressed: _reset, child: const Text('Reset'))
          else
            FilledButton(
              onPressed: _opening ? null : _openChallenge,
              child: Text(_opening ? 'Opening…' : 'Verify'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FieldLabel(label: 'CAPTCHA', required: true),
          const SizedBox(height: 7),
          ShakeOnError(
            trigger: _shake,
            child: widget.config.recaptchaEnabled
                ? _realCaptcha(context)
                : Container(
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.errorText == null ? c.border : c.red,
                      ),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        value: _checked,
                        onChanged: (value) {
                          setState(() => _checked = value ?? false);
                          widget.onToken(_checked ? 'dev' : null);
                        },
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          "I'm not a robot",
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Checked on the server as well.',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
          ),
          if (widget.errorText != null) ...[
            const SizedBox(height: 5),
            Text(
              widget.errorText!,
              style: TextStyle(fontSize: 11, color: c.red),
            ),
          ],
        ],
      ),
    );
  }
}
