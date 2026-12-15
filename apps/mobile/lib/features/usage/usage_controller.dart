import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../authentication/auth_controller.dart';

class UsageSummaryModel {
  const UsageSummaryModel({
    required this.planName,
    required this.productId,
    required this.subscriptionStatus,
    required this.monthlyAllowanceMinutes,
    required this.allocatedSeconds,
    required this.consumedSeconds,
    required this.remainingSeconds,
    required this.usedMinutes,
    required this.remainingMinutes,
    required this.periodStart,
    required this.periodEnd,
  });

  const UsageSummaryModel.freeDefaults()
      : planName = 'Free',
        productId = 'svaram_free',
        subscriptionStatus = 'free',
        monthlyAllowanceMinutes = 15,
        allocatedSeconds = 900,
        consumedSeconds = 0,
        remainingSeconds = 900,
        usedMinutes = 0,
        remainingMinutes = 15,
        periodStart = '',
        periodEnd = '';

  final String planName;
  final String productId;
  final String subscriptionStatus;
  final int monthlyAllowanceMinutes;
  final int allocatedSeconds;
  final int consumedSeconds;
  final int remainingSeconds;
  final int usedMinutes;
  final int remainingMinutes;
  final String periodStart;
  final String periodEnd;

  double get progressRatio {
    if (allocatedSeconds <= 0) return 0;
    return (consumedSeconds / allocatedSeconds).clamp(0.0, 1.0);
  }

  double get remainingRatio {
    if (allocatedSeconds <= 0) return 1;
    return (remainingSeconds / allocatedSeconds).clamp(0.0, 1.0);
  }

  factory UsageSummaryModel.fromJson(Map<String, dynamic> json) {
    return UsageSummaryModel(
      planName: (json['planName'] as String?) ?? 'Free',
      productId: (json['productId'] as String?) ?? 'svaram_free',
      subscriptionStatus: (json['subscriptionStatus'] as String?) ?? 'free',
      monthlyAllowanceMinutes: (json['monthlyAllowanceMinutes'] as int?) ?? 15,
      allocatedSeconds: (json['allocatedSeconds'] as int?) ?? 900,
      consumedSeconds: (json['consumedSeconds'] as int?) ?? 0,
      remainingSeconds: (json['remainingSeconds'] as int?) ?? 900,
      usedMinutes: (json['usedMinutes'] as int?) ?? 0,
      remainingMinutes: (json['remainingMinutes'] as int?) ?? 15,
      periodStart: (json['periodStart'] as String?) ?? '',
      periodEnd: (json['periodEnd'] as String?) ?? '',
    );
  }
}

final usageSummaryProvider = FutureProvider<UsageSummaryModel>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (auth.status != AuthStatus.authenticated) {
    return const UsageSummaryModel.freeDefaults();
  }
  final api = ref.watch(apiClientProvider);
  final bridge = ref.watch(nativeBridgeProvider);
  try {
    final data = await api.get('/api/usage');
    final model = UsageSummaryModel.fromJson(data);
    await bridge.syncNativeState(
      maxRecordingSeconds: model.planName == 'Pro' ? 300 : 120,
    );
    return model;
  } catch (_) {
    return const UsageSummaryModel.freeDefaults();
  }
});

class TranscriptItem {
  const TranscriptItem({
    required this.id,
    required this.jobId,
    required this.transcriptText,
    required this.audioDurationSeconds,
    required this.language,
    required this.createdAt,
    this.detectedLanguage,
    this.confidence,
  });

  final String id;
  final String jobId;
  final String transcriptText;
  final int audioDurationSeconds;
  final String language;
  final String createdAt;
  final String? detectedLanguage;
  final double? confidence;

  factory TranscriptItem.fromJson(Map<String, dynamic> json) {
    return TranscriptItem(
      id: json['id'] as String,
      jobId: json['jobId'] as String,
      transcriptText: (json['transcriptText'] as String?) ?? '',
      detectedLanguage: json['detectedLanguage'] as String?,
      confidence: (json['confidence'] as num?)?.toDouble(),
      audioDurationSeconds: (json['audioDurationSeconds'] as int?) ?? 0,
      language: (json['language'] as String?) ?? 'multi',
      createdAt: (json['createdAt'] as String?) ?? '',
    );
  }
}

final localPreviewHistoryProvider = StateProvider<List<TranscriptItem>>((ref) => const []);

final transcriptHistoryProvider = FutureProvider<List<TranscriptItem>>((ref) async {
  final auth = ref.watch(authControllerProvider);
  final localItems = ref.watch(localPreviewHistoryProvider);
  if (auth.status != AuthStatus.authenticated) {
    return localItems;
  }
  final api = ref.watch(apiClientProvider);
  try {
    final data = await api.get('/api/transcription/history', queryParameters: {
      'page': 1,
      'limit': 30,
    });
    final items = (data['items'] as List<dynamic>?) ?? const [];
    return items
        .map((e) => TranscriptItem.fromJson(e as Map<String, dynamic>))
        .toList();
  } catch (_) {
    return localItems;
  }
});
