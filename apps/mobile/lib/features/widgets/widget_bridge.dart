import 'package:flutter/services.dart';

// Keep the widget entry points disabled while retaining the implementation.
// Restore the widget activity and receiver in AndroidManifest.xml to re-enable it.
const androidHomeWidgetEnabled = false;

class WidgetBridge {
  const WidgetBridge();

  static const _channel = MethodChannel('com.svaram.app/widget');

  Future<Map<String, String>> getTheme() async =>
      await _channel.invokeMapMethod<String, String>('getTheme') ?? const {};

  Future<void> setTheme(String background, String accent) =>
      _channel.invokeMethod<void>('setTheme', {
        'background': background,
        'accent': accent,
      });

  Future<bool> pin() => _flag('pin');

  Future<bool> hasRecordRequest() => _flag('hasRecordRequest');

  Future<bool> takeRecordRequest() => _flag('takeRecordRequest');

  Future<bool> _flag(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> syncUsage({
    required int remainingSeconds,
    required int allocatedSeconds,
    required String periodEnd,
  }) =>
      _channel.invokeMethod<void>('syncUsage', {
        'remainingSeconds': remainingSeconds,
        'allocatedSeconds': allocatedSeconds,
        'periodEndMs': DateTime.tryParse(periodEnd)?.millisecondsSinceEpoch,
      });
}
