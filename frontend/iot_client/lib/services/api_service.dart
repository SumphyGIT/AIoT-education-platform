import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static String _baseUrl = '/api';
  static String? _token;

  static void setToken(String token) {
    _token = token;
  }

  static void setBaseUrl(String url) {
    _baseUrl = url;
  }

  static String get baseUrl => _baseUrl;

  static Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  // ============ Auth ============
  static Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '连接失败: $e'};
    }
  }

  // ============ Devices ============
  static Future<Map<String, dynamic>> getDevices({String? type}) async {
    final url = type != null
        ? '$_baseUrl/devices?type=$type'
        : '$_baseUrl/devices';
    try {
      final res = await http.get(Uri.parse(url), headers: _headers).timeout(const Duration(seconds: 10));
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getDevice(String deviceId) async {
    if (deviceId.isEmpty) return {'success': false, 'error': 'deviceId为空'};
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/devices/$deviceId'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getDeviceStats() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/devices/stats'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  // ============ Experiments ============
  static Future<Map<String, dynamic>> getExperiments() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/experiments'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getExperiment(String code) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/experiments/$code'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  // ============ Agent ============
  static Future<Map<String, dynamic>> getAgentStatus() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/agent/status'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getSystemStats() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/agent/stats'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> startExperiment(String code, int userId) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/agent/experiment/start'),
        headers: _headers,
        body: jsonEncode({'experimentCode': code, 'userId': userId}),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> autoExecute(String code, int userId) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/agent/experiment/auto/$code'),
        headers: _headers,
        body: jsonEncode({'userId': userId}),
      ).timeout(const Duration(seconds: 30));
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '执行超时或失败: $e'};
    }
  }

  static Future<Map<String, dynamic>> getGuidance(String experimentCode, int step) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/agent/guidance/$experimentCode/$step'),
        headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> diagnoseDevice(String deviceId) async {
    if (deviceId.isEmpty) return {'success': false, 'error': 'deviceId为空'};
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/agent/diagnose/$deviceId'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> sendCommand(
      String deviceId, String cmd, Map<String, dynamic>? params) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/agent/command/$deviceId'),
        headers: _headers,
        body: jsonEncode({'cmd': cmd, 'params': params}),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> simulateData(
      String deviceId, Map<String, dynamic>? data) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/agent/simulate/$deviceId'),
        headers: _headers,
        body: data != null ? jsonEncode(data) : null,
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> simulateAll() async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/agent/simulate/all'),
        headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getAlerts({int resolved = 0}) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/agent/alerts?resolved=$resolved'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getAllAlerts() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/agent/alerts?resolved=all'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> resolveAlert(int alertId) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/agent/alerts/$alertId/resolve'),
        headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  // ============ Data ============
  static Future<Map<String, dynamic>> getSensorData(String deviceId, {int limit = 0}) async {
    if (deviceId.isEmpty) return {'success': false, 'error': 'deviceId为空'};
    try {
      final url = limit > 0 
          ? '$_baseUrl/data/sensor/$deviceId?limit=$limit'
          : '$_baseUrl/data/sensor/$deviceId';
      final res = await http.get(
        Uri.parse(url), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getExperimentRecords(int userId) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/data/records?userId=$userId'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getSensorTrend(
      String deviceId, String dataType,
      {int hours = 1, int intervalSec = 300}) async {
    if (deviceId.isEmpty) return {'success': false, 'error': 'deviceId为空'};
    try {
      final url = '$_baseUrl/data/sensor/$deviceId/trend?dataType=$dataType&hours=$hours&intervalSec=$intervalSec';
      final res = await http.get(Uri.parse(url), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  // ============ Users ============
  static Future<Map<String, dynamic>> getUsers() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/users'), headers: _headers);
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> createUser(Map<String, dynamic> user) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/users'),
        headers: _headers,
        body: jsonEncode(user),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> updateUser(int id, Map<String, dynamic> user) async {
    try {
      final res = await http.put(
        Uri.parse('$_baseUrl/users/$id'),
        headers: _headers,
        body: jsonEncode(user),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> deleteUser(int id) async {
    try {
      final res = await http.delete(
        Uri.parse('$_baseUrl/users/$id'),
        headers: _headers,
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  // ============ AI Lab ============
  static Future<Map<String, dynamic>> sendAiMessage(String message, String sessionId) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/ai/chat'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'message': message, 'sessionId': sessionId}),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> getKeyStatus() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/ai/key-status'),
        headers: _headers,
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }

  static Future<Map<String, dynamic>> bindDeepSeekKey(String apiKey) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/ai/bind-key'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'deepseekApiKey': apiKey}),
      );
      return jsonDecode(res.body);
    } catch (e) {
      return {'success': false, 'error': '$e'};
    }
  }
}
