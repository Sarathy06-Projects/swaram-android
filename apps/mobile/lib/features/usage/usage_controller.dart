import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../authentication/auth_controller.dart';

class WeeklyActivityDay {
  const WeeklyActivityDay({
    required this.dayLabel,
    required this.date,
    required this.seconds,
    required this.minutes,
    required this.isToday,
  });

  final String dayLabel;
  final String date;
  final int seconds;
  final int minutes;
  final bool isToday;

  factory WeeklyActivityDay.fromJson(Map<String, dynamic> json) {
    return WeeklyActivityDay(
      dayLabel: (json['dayLabel'] as String?) ?? 'M',
      date: (json['date'] as String?) ?? '',
      seconds: (json['seconds'] as int?) ?? 0,
      minutes: (json['minutes'] as int?) ?? 0,
      isToday: (json['isToday'] as bool?) ?? false,
    );
  }
}

List<WeeklyActivityDay> defaultWeeklyActivity() {
  const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  final todayIdx = DateTime.now().weekday - 1;
  return List.generate(7, (idx) {
    return WeeklyActivityDay(
      dayLabel: labels[idx],
      date: '',
      seconds: 0,
      minutes: 0,
      isToday: idx == todayIdx,
    );
  }, growable: false);
}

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
    this.weeklyTotalMinutes = 0,
    this.weeklyActivity = const [],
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
        periodEnd = '',
        weeklyTotalMinutes = 0,
        weeklyActivity = const [];

  final String planName;
  final String productId;
  final String subscriptionStatus;
  final int monthlyAllowanceMinutes;
  final int allocatedSeconds;
  final int consumedSeconds;
  final int remainingSeconds;

  int get recordingLimitSeconds =>
      remainingSeconds.clamp(1, planName == 'Pro' ? 10800 : 120);
  final int usedMinutes;
  final int remainingMinutes;
  final String periodStart;
  final String periodEnd;
  final int weeklyTotalMinutes;
  final List<WeeklyActivityDay> weeklyActivity;

  List<WeeklyActivityDay> get resolvedWeeklyActivity =>
      weeklyActivity.length == 7 ? weeklyActivity : defaultWeeklyActivity();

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
      weeklyTotalMinutes: (json['weeklyTotalMinutes'] as int?) ?? 0,
      weeklyActivity: ((json['weeklyActivity'] as List<dynamic>?) ?? const [])
          .map((e) => WeeklyActivityDay.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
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
      maxRecordingSeconds: model.recordingLimitSeconds,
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
