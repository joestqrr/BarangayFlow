// Server address control — one APK, any backend.
//
// A demo build bakes a LAN IP in at compile time; when the Wi-Fi changes the
// PC's address, the app can no longer reach the API. This control lets the
// address be retyped on the sign-in screen instead of rebuilding the APK.
import 'package:flutter/material.dart';

import '../api/api_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// Sign-in footer line: `Server: 192.168.1.33:5000 [Change]`.
class ServerAddressLink extends StatelessWidget {
  const ServerAddressLink({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.dns_outlined, size: 14, color: c.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            'Server: $serverAuthority',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
          ),
        ),
        TextButton(
          onPressed: () => showServerAddressDialog(context),
          child: Text(
            'Change',
            style: TextStyle(
              fontSize: AppTokens.fsSmall,
              fontWeight: FontWeight.w700,
              color: c.primary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens the address editor. Pre-filled with the live address.
Future<void> showServerAddressDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _ServerAddressDialog(),
  );
}

class _ServerAddressDialog extends StatefulWidget {
  const _ServerAddressDialog();

  @override
  State<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends State<_ServerAddressDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: resolvedApiBaseUrl);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _save() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Enter the server address.');
      return;
    }
    if (normalizeBaseUrl(raw).isEmpty) {
      setState(() => _error = 'That does not look like a server address.');
      return;
    }
    await saveServerOverride(raw);
    if (!mounted) return;
    _finish('Server set to $serverAuthority. Sign in again.');
  }

  Future<void> _useDefault() async {
    await clearServerOverride();
    if (!mounted) return;
    _finish('Server reset to the default ($apiBaseUrl).');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AlertDialog(
      title: const Text('Server address'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Where the app looks for the API. On a phone, use the PC running '
            'the backend — both devices must be on the same Wi-Fi.',
            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: 'http://192.168.1.33:5000'),
            onSubmitted: (_) => _save(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Build default: $apiBaseUrl',
            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _useDefault, child: const Text('Use default')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
