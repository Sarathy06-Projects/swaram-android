import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/core/network/api_client.dart';
import 'package:svaram/core/storage/secure_session_storage.dart';

StoredSession session(String token) => StoredSession(
      token: token,
      expiresAt: '2030-01-01T00:00:00Z',
      userId: token,
      email: '$token@example.test',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late Map<String, String> values;
  late int reads;
  Completer<String?>? heldRead;
  bool failRead = false;

  setUp(() {
    reads = 0;
    values = {'svaram_session_v1': jsonEncode(session('first').toJson())};
    heldRead = null;
    failRead = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final key = args['key'] as String;
      switch (call.method) {
        case 'read':
          reads++;
          if (failRead) {
            failRead = false;
            throw PlatformException(code: 'STORAGE_BUSY');
          }
          return heldRead?.future ?? Future.value(values[key]);
        case 'write':
          values[key] = args['value'] as String;
          return null;
        case 'delete':
          values.remove(key);
          return null;
        default:
          throw StateError('Unexpected storage method: ${call.method}');
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('100 concurrent session reads decrypt once and writes invalidate cache',
      () async {
    final storage = SecureSessionStorage();
    final sessions =
        await Future.wait(List.generate(100, (_) => storage.readSession()));
    expect(sessions.every((s) => s?.token == 'first'), isTrue);
    expect(reads, 1);
    await storage.saveSession(session('second'));
    expect((await storage.readSession())?.token, 'second');
    expect(reads, 1);
    await storage.clearSession();
    expect(await storage.readSession(), isNull);
  });

  test('a late encrypted read cannot resurrect a cleared session', () async {
    final storage = SecureSessionStorage();
    heldRead = Completer<String?>();
    final pending = storage.readSession();
    await Future<void>.delayed(Duration.zero);
    await storage.clearSession();
    heldRead!.complete(jsonEncode(session('first').toJson()));
    expect(await pending, isNull);
    expect(await storage.readSession(), isNull);
  });

  test('transient encrypted storage failures are retried', () async {
    final storage = SecureSessionStorage();
    failRead = true;
    expect(await storage.readSession(), isNull);
    expect((await storage.readSession())?.token, 'first');
    expect(reads, 2);
  });

  test('identical simultaneous GETs coalesce, later reads fetch fresh data',
      () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    final gate = Completer<void>();
    final intercepted = Completer<void>();
    var requests = 0;
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      requests++;
      if (!intercepted.isCompleted) intercepted.complete();
      await gate.future;
      handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{'request': requests}));
    }));
    final api = ApiClient(SecureSessionStorage(), dio: dio);
    final pending = List.generate(
        100,
        (i) => api.get('/api/usage',
            queryParameters: i.isEven ? {'a': 1, 'b': 2} : {'b': 2, 'a': 1}));
    await intercepted.future;
    expect(requests, 1);
    gate.complete();
    await Future.wait(pending);
    await api.get('/api/usage', queryParameters: {'a': 1, 'b': 2});
    expect(requests, 2);
    dio.close();
  });

  test('different accounts never share pending GET responses', () async {
    final storage = SecureSessionStorage();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    final gate = Completer<void>();
    final firstIntercepted = Completer<void>();
    final secondIntercepted = Completer<void>();
    final tokens = <String?>[];
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      tokens.add(options.headers['Authorization'] as String?);
      if (tokens.length == 1) firstIntercepted.complete();
      if (tokens.length == 2) secondIntercepted.complete();
      await gate.future;
      handler.resolve(Response(
          requestOptions: options, statusCode: 200, data: <String, dynamic>{}));
    }));
    final api = ApiClient(storage, dio: dio);
    final first = api.get('/api/usage');
    await firstIntercepted.future;
    await storage.saveSession(session('second'));
    final second = api.get('/api/usage');
    await secondIntercepted.future;
    expect(tokens.toSet(), {'Bearer first', 'Bearer second'});
    gate.complete();
    await Future.wait([first, second]);
    dio.close();
  });

  test('a completed mutation forces a fresh GET while an older read is pending',
      () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    final firstIntercepted = Completer<void>();
    final secondIntercepted = Completer<void>();
    final gate = Completer<void>();
    var reads = 0;
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      if (options.method == 'GET') {
        reads++;
        if (reads == 1) firstIntercepted.complete();
        if (reads == 2) secondIntercepted.complete();
        await gate.future;
      }
      handler.resolve(Response(
          requestOptions: options, statusCode: 200, data: <String, dynamic>{}));
    }));
    final api = ApiClient(SecureSessionStorage(), dio: dio);
    final oldRead = api.get('/api/preferences');
    await firstIntercepted.future;
    await api.patch('/api/preferences', data: {'historyEnabled': false});
    final freshRead = api.get('/api/preferences');
    await secondIntercepted.future;
    expect(reads, 2);
    gate.complete();
    await Future.wait([oldRead, freshRead]);
    dio.close();
  });
}
