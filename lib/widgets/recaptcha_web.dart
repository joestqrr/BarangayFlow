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
      if (data is Map && data['type'] == 'barangayflow-recaptcha') {
        final token = data['token'];
        if (token is String && token.isNotEmpty) widget.onToken(token);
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
      height: widget.height,
      width: double.infinity,
      child: _viewType == null
          ? const SizedBox.shrink()
          : HtmlElementView(viewType: _viewType!),
    );
  }
}
