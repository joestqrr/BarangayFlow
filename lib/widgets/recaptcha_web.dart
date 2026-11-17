import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Google reCAPTCHA v2 widget.
///
/// The widget itself is Google's script on a small page served by the API
/// (`/api/secure/captcha`). It posts the token to this frame, and an empty
/// token when it expires, so the form can never submit a stale answer. The
/// secret key never reaches the browser.
///
/// This box is deliberately given a fixed, generous height by its parent (the
/// CAPTCHA dialog). Google answers with a 78px checkbox most of the time but
/// escalates to a ~520px image grid when it distrusts the traffic; giving it
/// one size that fits both avoids the clipped, scrollbar-ridden widget.
class RecaptchaBox extends StatefulWidget {
  const RecaptchaBox({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    required this.onToken,
    this.height = 540,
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
      if (data is! Map) return;
      final type = data['type'];
      if (type == 'barangayflow-recaptcha') {
        final token = data['token'];
        widget.onToken(token is String && token.isNotEmpty ? token : null);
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
      height: widget.height,
      width: double.infinity,
      child: _viewType == null
          ? const SizedBox.shrink()
          : HtmlElementView(viewType: _viewType!),
    );
  }
}
