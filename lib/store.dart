import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef RowData = Map<String, dynamic>;

List<RowData> rows(Object? value) => (value as List? ?? [])
    .map((row) => Map<String, dynamic>.from(row as Map))
    .toList();

class ServiceFault implements Exception {
  final String message;
  final int code;
  const ServiceFault(this.message, this.code);
  @override
  String toString() => message;
}

class HalaqatStore {
  final SharedPreferences preferences;
  String endpoint = '', token = '';
  RowData? state;

  HalaqatStore(this.preferences) {
    endpoint =
        preferences.getString('endpoint') ??
        const String.fromEnvironment('HALAQAT_ENDPOINT');
    token = preferences.getString('token') ?? '';
    final cache = preferences.getString('snapshot');
    if (cache != null) state = jsonDecode(cache) as RowData;
  }

  String get login => (state?['user'] as Map?)?['login'] as String? ?? '';
  String get queueKey => 'queue:$endpoint:$login';
  List<RowData> get pending =>
      rows(jsonDecode(preferences.getString(queueKey) ?? '[]'));

  static bool validEndpoint(String value) {
    final url = Uri.tryParse(value);
    return url != null &&
        url.scheme == 'https' &&
        url.host == 'script.google.com' &&
        RegExp(r'^/macros/s/[a-zA-Z0-9_-]+/exec$').hasMatch(url.path) &&
        !url.hasQuery &&
        !url.hasFragment &&
        url.userInfo.isEmpty;
  }

  Future<RowData> call(String action, [RowData fields = const {}]) async {
    final client = http.Client();
    try {
      final request = http.Request('POST', Uri.parse(endpoint))
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'action': action, 'token': token, ...fields});
      final streamed = await client
          .send(request)
          .timeout(const Duration(seconds: 35));
      var result = await http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 35));
      if ([302, 303].contains(result.statusCode)) {
        final redirect = Uri.tryParse(result.headers['location'] ?? '');
        if (redirect == null ||
            redirect.scheme != 'https' ||
            redirect.host != 'script.googleusercontent.com') {
          throw const ServiceFault(
            'تعذّر الوصول إلى النشر. تحقّق من عنوان بوابة أترجة وإعدادات الوصول.',
            503,
          );
        }
        final follow = http.Request('GET', redirect)..followRedirects = false;
        result = await http.Response.fromStream(
          await client.send(follow).timeout(const Duration(seconds: 35)),
        ).timeout(const Duration(seconds: 35));
      }
      if (result.statusCode != 200) {
        throw const ServiceFault('خدمة أترجة غير متاحة حالياً.', 503);
      }
      final data = jsonDecode(utf8.decode(result.bodyBytes)) as RowData;
      if (data['ok'] != true)
        throw ServiceFault('${data['message']}', data['code'] as int? ?? 500);
      return data;
    } catch (error) {
      if (error is ServiceFault) rethrow;
      throw const ServiceFault(
        'تعذّر الاتصال. تبقى عمليات المعلّم محفوظة للمزامنة.',
        503,
      );
    } finally {
      client.close();
    }
  }

  Future<void> startSession(String address, String login, String code) async {
    final oldEndpoint = endpoint, oldToken = token;
    endpoint = address;
    token = '';
    try {
      final result = await call('login', {'login': login, 'code': code});
      token = result['token'] as String;
      await preferences.setString('endpoint', endpoint);
      await preferences.setString('token', token);
      await adopt(result);
    } catch (_) {
      endpoint = oldEndpoint;
      token = oldToken;
      rethrow;
    }
  }

  Future<void> adopt(RowData response) async {
    final snapshot = Map<String, dynamic>.from(response['state'] as Map);
    await preferences.setString('snapshot', jsonEncode(snapshot));
    state = snapshot;
  }

  Future<void> save(List<RowData> events) async {
    final ok = await preferences.setString(
      queueKey,
      jsonEncode([...pending, ...events]),
    );
    if (!ok) throw const ServiceFault('تعذّر الحفظ على الجهاز.', 500);
  }

  Future<void> sync() async {
    final key = queueKey;
    var queued = pending;
    if (queued.isEmpty) return adopt(await call('snapshot'));
    while (queued.isNotEmpty) {
      final batch = queued.take(50).toList();
      await adopt(await call('sync', {'events': batch}));
      final sent = batch.map((event) => event['id']).toSet();
      queued = pending.where((event) => !sent.contains(event['id'])).toList();
      await preferences.setString(key, jsonEncode(queued));
    }
  }

  Future<void> logout() async {
    // The local session always closes, including on an offline device.
    try {
      if (token.isNotEmpty) await call('logout');
    } on ServiceFault {
      /* Token expires on the server. */
    }
    await preferences.remove('token');
    await preferences.remove('snapshot');
    token = '';
    state = null;
  }
}
