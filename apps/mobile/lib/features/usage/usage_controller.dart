import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../authentication/auth_controller.dart';
import '../widgets/widget_bridge.dart';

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
}

int _activityMinutes(int seconds) =>
    seconds == 0 ? 0 : math.max(1, (seconds / 60).round());

List<WeeklyActivityDay> defaultWeeklyActivity() {
  const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  final todayIdx = DateTime.now().toUtc().weekday - 1;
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

/// The usage ledger reports Monday through Sunday in UTC. Keep these calendar
/// dates in UTC even when the device is west of Greenwich.
List<WeeklyActivityDay> parseWeeklyActivity(Object? raw) {
  if (raw is! List || raw.length != 7) return const [];
  final days = <WeeklyActivityDay>[];
  DateTime? expected;
  for (final row in raw) {
    if (row is! Map<String, dynamic>) return const [];
    final date = row['date'];
    final seconds = row['seconds'];
    if (date is! String || seconds is! int || seconds < 0) return const [];
    final utc = DateTime.tryParse('${date}T00:00:00Z');
    if (utc == null ||
        utc.toIso8601String().split('T').first != date ||
        utc.weekday != days.length + 1 ||
        (expected != null && utc != expected)) {
      return const [];
    }
    expected = utc.add(const Duration(days: 1));
    days.add(WeeklyActivityDay(
      date: date,
      dayLabel: 'MTWTFSS'[days.length],
      seconds: seconds,
      minutes: _activityMinutes(seconds),
      isToday: row['isToday'] == true,
    ));
  }
  return days;
}

class StorePlan {
  const StorePlan(this.name, this.id, this.minutes, this.period);
  final String name, id, period;
  final int minutes;

  static Map<String, StorePlan> parse(Object? raw) {
    final plans = <String, StorePlan>{};
    if (raw is List) {
      for (final item in raw.whereType<Map>()) {
        final id = item['productId'],
            name = item['planName'],
            minutes = item['monthlyMinutes'],
            period = item['billingPeriod'];
        if (id is! String || id.isEmpty || minutes is! int || minutes <= 0) {
          continue;
        }
        if (name == 'Pro' && period == 'monthly' ||
            name == 'Max' && period == 'yearly' ||
            name == 'Free' && period == 'free') {
          plans[name as String] =
              StorePlan(name, id, minutes, period as String);
        }
      }
    }
    return plans;
  }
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
    this.plans = const {},
    this.weeklyTotalMinutes = 0,
    this.weeklyActivity = const [],
  });

  const UsageSummaryModel.freeDefaults()
      : plans = const {},
        planName = 'Free',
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

  final Map<String, StorePlan> plans;
  bool get isPaid => planName == 'Pro' || planName == 'Max';
  final String planName;
  final String productId;
  final String subscriptionStatus;
  final int monthlyAllowanceMinutes;
  final int allocatedSeconds;
  final int consumedSeconds;
  final int remainingSeconds;

  int get recordingLimitSeconds =>
      remainingSeconds.clamp(1, isPaid ? 10800 : 120);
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
    final days = parseWeeklyActivity(json['weeklyActivity']);
    final seconds = days.fold<int>(0, (sum, day) => sum + day.seconds);
    return UsageSummaryModel(
      plans: StorePlan.parse(json['plans']),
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
      weeklyTotalMinutes: days.isEmpty
          ? (json['weeklyTotalMinutes'] as int?) ?? 0
          : _activityMinutes(seconds),
      weeklyActivity: days,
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
  // Overlay dictation can finish while Flutter is in the background.
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  final now = DateTime.now().toUtc();
  final midnight = DateTime.utc(now.year, now.month, now.day + 1);
  final rollover = Timer(midnight.difference(now), ref.invalidateSelf);
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    lifecycle.dispose();
    rollover.cancel();
  });

  final model = UsageSummaryModel.fromJson(await api.get('/api/usage'));
  try {
    await bridge.syncNativeState(
        maxRecordingSeconds: model.recordingLimitSeconds);
  } catch (_) {
    // A native sync failure does not invalidate the server's usage data.
  }
  if (androidHomeWidgetEnabled && !disposed) {
    try {
      await const WidgetBridge().syncUsage(
        remainingSeconds: model.remainingSeconds,
        allocatedSeconds: model.allocatedSeconds,
        periodEnd: model.periodEnd,
      );
    } catch (_) {
      // The widget is available only on Android.
    }
  }
  return model;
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

final localPreviewHistoryProvider =
    StateProvider<List<TranscriptItem>>((ref) => const []);

final transcriptHistoryProvider =
    FutureProvider<List<TranscriptItem>>((ref) async {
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
