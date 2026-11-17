import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Google reCAPTCHA v2 checkbox.
///
/// The checkbox itself is Google's script on a small page served by the API
/// (`/api/secure/captcha`). It posts `{type, token}` to the parent frame, and
/// this widget forwards the token to the form. The secret key never reaches
/// the browser.
class RecaptchaBox extends StatefulWidget {
  const RecaptchaBox({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    required this.onToken,
    this.height = 82,
  });

  final String siteKey;
  final String baseUrl;
  final ValueChanged<String?> onToken;
  final double height;

  @override
  State<RecaptchaBox> createState() => _RecaptchaBoxState();
}

class _RecaptchaBoxState extends State<RecaptchaBox> {
  String? _viewType;
  web.EventListener? _listener;
  late double _height = widget.height;

  @override
  void initState() {
    super.initState();
    final id = 'bf-recaptcha-${DateTime.now().microsecondsSinceEpoch}';
    _viewType = id;
    ui_web.platformViewRegistry.registerViewFactory(id, (int viewId) {
      final iframe =
          web.document.createElement('iframe') as web.HTMLIFrameElement;
      iframe.src = '${widget.baseUrl}/api/secure/captcha';
      iframe.title = 'reCAPTCHA';
      iframe.style
        ..border = 'none'
        ..width = '100%'
        ..height = '100%'
        ..backgroundColor = 'transparent';
      return iframe;
    });

    _listener = ((web.Event event) {
      final message = event as web.MessageEvent;
      final data = message.data?.dartify();
      if (data is! Map) return;
      final type = data['type'];
      if (type == 'barangayflow-recaptcha') {
        final token = data['token'];
        widget.onToken(token is String && token.isNotEmpty ? token : null);
        return;
      }
      if (type == 'barangayflow-recaptcha-resize') {
        // Google swaps the 78px checkbox for a ~520px image challenge. The
        // page reports the real height so the challenge is never clipped
        // behind scrollbars.
        final reported = data['height'];
        if (reported is num) {
          final next = reported.toDouble().clamp(78.0, 620.0);
          if ((next - _height).abs() > 2 && mounted) {
            setState(() => _height = next);
          }
        }
        return;
      }
      if (type == 'barangayflow-recaptcha-error') {
        widget.onToken(null);
      }
    }).toJS;
    web.window.addEventListener('message', _listener);
  }

  @override
  void dispose() {
    if (_listener != null) {
      web.window.removeEventListener('message', _listener);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      width: double.infinity,
      child: _viewType == null
          ? const SizedBox.shrink()
          : HtmlElementView(viewType: _viewType!),
    );
  }
}
