// import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../core/services/deepgram_upload_service.dart';
import '../core/services/native_bridge.dart';
import '../core/storage/secure_session_storage.dart';

final sessionStorageProvider = Provider<SecureSessionStorage>((ref) {
  return SecureSessionStorage();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(sessionStorageProvider));
});

final nativeBridgeProvider = Provider<NativeBridge>((ref) {
  return NativeBridge();
});

final deepgramUploadServiceProvider = Provider<DeepgramUploadService>((ref) {
  return DeepgramUploadService();
});

final googleSignInProvider = Provider<GoogleSignIn>((ref) {
  return GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: AppConfig.googleServerClientId.isEmpty
        ? null
        : AppConfig.googleServerClientId,
  );
});

// final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);
