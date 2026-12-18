import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../errors/app_exception.dart';

/// One process-local debug sample, visible only in the debugger. Never print
/// transcript contents, custom vocabulary, upload URLs or bearer credentials.
class SpeechDiagnostics {
  static final latest = <String, Object?>{};
  static void record(Map<String, Object?> fields, {bool reset = false}) {
    if (!kDebugMode) return;
    if (reset) latest.clear();
    latest.addAll(fields);
    debugPrint('Speech ${Map.of(fields)
      ..remove("raw")
      ..remove("final")}');
  }
}

/// Strictly validate the canonical PCM header written by WavAudioRecorder.
/// No re-encoding and no large allocations even for hours of audio.
Future<void> validateRecording(File file) async {
  final size = await file.length();
  if (size <= 44) {
    throw const AppException(
        code: 'RECORDING_TOO_SHORT', message: 'The recording is empty.');
  }
  final handle = await file.open();
  try {
    final header = await handle.read(44);
    final data = ByteData.sublistView(header);
    int u32(int offset) => data.getUint32(offset, Endian.little);
    int u16(int offset) => data.getUint16(offset, Endian.little);
    final rate = header.length == 44 ? u32(24) : 0;
    if (header.length != 44 ||
        u32(0) != 0x46464952 ||
        u32(4) != size - 8 ||
        u32(8) != 0x45564157 ||
        u32(12) != 0x20746d66 ||
        u32(16) != 16 ||
        u16(20) != 1 ||
        u16(22) != 1 ||
        ![16000, 44100, 48000].contains(rate) ||
        u32(28) != rate * 2 ||
        u16(32) != 2 ||
        u16(34) != 16 ||
        u32(36) != 0x61746164 ||
        u32(40) != size - 44 ||
        size.isOdd) {
      throw const AppException(
          code: 'INVALID_WAV',
          message:
              'Recording is incomplete or has an unsupported audio format.');
    }
    SpeechDiagnostics.record({
      'format': 'wav/pcm16',
      'channels': 1,
      'rate': rate,
      'seconds': (size - 44) / (2 * rate)
    });
  } finally {
    await handle.close();
  }
}
