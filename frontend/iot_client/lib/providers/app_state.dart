import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/experiment.dart';
import '../models/device.dart';
import '../models/sensor_data.dart';
import '../models/alert.dart';
import '../models/ai_message.dart';
import '../models/platform_user.dart';
import '../services/api_service.dart';

class AppState extends ChangeNotifier {
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String _username = '';
  String _role = '';
  String _name = '';
  String _serverUrl = '/api';

  List<Experiment> _experiments = [];
  List<Device> _devices = [];
  List<AlertLog> _alerts = [];
  List<AiMessage> _aiMessages = [];
  String? _aiError;
  List<String> _loginHistory = [];
  List<String> _sessionHistory = [];  // 纯内存，关页即忘
  Map<String, dynamic>? _agentStatus;
  Map<String, dynamic>? _systemStats;
  RealtimeData? _realtimeData;
  Map<String, dynamic>? _diagnosisResult;
  Map<String, dynamic>? _experimentResult;
  String? _errorMessage;
  List<PlatformUser> _users = [];
  bool _usersLoaded = false;

  // Getters
  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  String get username => _username;
  String get role => _role;
  String get name => _name;
  String get serverUrl => _serverUrl;
  List<Experiment> get experiments => _experiments;
  List<Device> get devices => _devices;
  List<AlertLog> get alerts => _alerts;
  List<AiMessage> get aiMessages => _aiMessages;
  String? get aiError => _aiError;
  Map<String, dynamic>? get agentStatus => _agentStatus;
  Map<String, dynamic>? get systemStats => _systemStats;
  RealtimeData? get realtimeData => _realtimeData;
  Map<String, dynamic>? get diagnosisResult => _diagnosisResult;
  Map<String, dynamic>? get experimentResult => _experimentResult;
  String? get errorMessage => _errorMessage;
  List<String> get loginHistory => _loginHistory;
  List<String> get sessionHistory => _sessionHistory;
  List<PlatformUser> get users => _users;
  bool get usersLoaded => _usersLoaded;

  void setServerUrl(String url) {
    _serverUrl = url;
    ApiService.setBaseUrl(url);
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final result = await ApiService.login(username, password);
    if (result['success'] == true) {
      _isLoggedIn = true;
      final data = result['data'] ?? result;
      _username = data['username'] ?? username;
      _role = data['role'] ?? 'student';
      _name = data['name'] ?? username;
      ApiService.setToken(data['token'] ?? '');

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', data['token'] ?? '');
      await prefs.setString('username', _username);
      await prefs.setString('role', _role);
      await prefs.setString('name', _name);
      await prefs.setString('serverUrl', _serverUrl);
      // 保存会话登录历史（关页即忘）
      _saveToSession(username);
    } else {
      _errorMessage = result['message'] ?? result['error'] ?? '登录失败';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadExperiments() async {
    final result = await ApiService.getExperiments();
    if (result['success'] == true) {
      _experiments = (result['data'] as List? ?? result['experiments'] as List? ?? [])
          .map((e) => Experiment.fromJson(e))
          .toList();
      notifyListeners();
    }
  }

  Future<void> loadDevices() async {
    final result = await ApiService.getDevices();
    if (result['success'] == true) {
      final list = result['data'] as List? ?? [];
      if (list.isNotEmpty) {
        _devices = list.map((d) => Device.fromJson(d)).toList();
      }
      notifyListeners();
    }
  }

  Future<void> loadAlerts() async {
    final result = await ApiService.getAllAlerts();  // 使用 getAllAlerts（resolved=all），统一数据源
    if (result['success'] == true) {
      final data = result['data'];
      final alertList = (data is Map ? data['alerts'] : data) as List? ?? [];
      _alerts = alertList
          .map((a) => AlertLog.fromJson(a))
          .toList();
      notifyListeners();
    }
  }

  Future<void> loadAgentStatus() async {
    final result = await ApiService.getAgentStatus();
    if (result['success'] == true) {
      _agentStatus = result['data'] as Map<String, dynamic>? ??
          Map<String, dynamic>.from(result);
      notifyListeners();
    }
  }

  Future<void> loadSystemStats() async {
    final result = await ApiService.getSystemStats();
    if (result['success'] == true) {
      _systemStats = result['data'] as Map<String, dynamic>? ??
          result['stats'] as Map<String, dynamic>?;
      notifyListeners();
    }
  }

  Future<void> startExperiment(String experimentCode) async {
    _isLoading = true;
    _experimentResult = null;
    _errorMessage = null;
    notifyListeners();

    final result = await ApiService.autoExecute(experimentCode, 1);
    _experimentResult = result;

    if (result['success'] != true) {
      _errorMessage = result['error'] ?? result['message'] ?? '实验执行失败';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> diagnoseDevice(String deviceId) async {
    _isLoading = true;
    _diagnosisResult = null;
    notifyListeners();

    final result = await ApiService.diagnoseDevice(deviceId);
    if (result['success'] == true) {
      _diagnosisResult = result['data']?['diagnosis'] as Map<String, dynamic>?;
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> simulateData(String deviceId) async {
    await ApiService.simulateData(deviceId, null);
    await loadDevices();
    await loadAgentStatus();
  }

  Future<void> simulateAll() async {
    _isLoading = true;
    notifyListeners();
    await ApiService.simulateAll();
    await loadDevices();
    await loadAgentStatus();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> resolveAlert(int alertId) async {
    await ApiService.resolveAlert(alertId);
    await loadAlerts();
  }

  void clearAlerts() {
    _alerts.clear();
    notifyListeners();
  }

  Future<void> sendDeviceCommand(String deviceId, String cmd, Map<String, dynamic>? params) async {
    await ApiService.sendCommand(deviceId, cmd, params);
    await loadDevices();
  }

  void updateRealtimeData(Map<String, dynamic> data) {
    _realtimeData = RealtimeData.fromJson(data);
    notifyListeners();
  }

  void clearDiagnosis() {
    _diagnosisResult = null;
    notifyListeners();
  }

  Future<void> sendAiMessage(String message, String sessionId) async {
    _aiError = null;
    _aiMessages.add(AiMessage(text: message, isUser: true));
    notifyListeners();

    final result = await ApiService.sendAiMessage(message, sessionId);
    if (result['success'] == true) {
      final data = result['data'];
      final reply = data?['reply']?.toString() ?? '（无回复）';
      final ms = data?['responseTimeMs'];
      _aiMessages.add(AiMessage(text: reply, responseTimeMs: ms));
    } else {
      final err = result['error']?.toString() ?? '请求失败';
      _aiMessages.add(AiMessage(text: '❌ $err'));
      _aiError = err;
    }
    notifyListeners();
  }

  void clearAiMessages() {
    _aiMessages.clear();
    _aiError = null;
    notifyListeners();
  }

  void addAiMessage(AiMessage msg) {
    _aiMessages.add(msg);
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearExperimentResult() {
    _experimentResult = null;
    notifyListeners();
  }

  Future<bool> tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    // 不重置 sessionHistory——让它跨登出保持
    if (token != null && token.isNotEmpty) {
      ApiService.setToken(token);
      _isLoggedIn = true;
      _username = prefs.getString('username') ?? '';
      _role = prefs.getString('role') ?? 'student';
      _name = prefs.getString('name') ?? '';
      _serverUrl = prefs.getString('serverUrl') ?? '/api';
      ApiService.setBaseUrl(_serverUrl);
      notifyListeners();
      return true;
    }
    return false;
  }

  Future<void> logout() async {
    _isLoggedIn = false;
    _username = '';
    _role = '';
    _name = '';
    _agentStatus = null;
    _systemStats = null;
    _experimentResult = null;
    _diagnosisResult = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    notifyListeners();
  }

  Future<void> loadUsers() async {
    if (_usersLoaded) return;
    final result = await ApiService.getUsers();
    if (result['success'] == true) {
      final list = result['data'] as List? ?? [];
      _users = list.map((u) => PlatformUser.fromJson(u)).toList();
      _usersLoaded = true;
      notifyListeners();
    } else {
      _errorMessage = result['message'] ?? '加载用户列表失败';
      notifyListeners();
    }
  }

  Future<bool> createUser(String username, String password, String role, String name) async {
    final result = await ApiService.createUser({
      'username': username,
      'password': password,
      'role': role,
      'name': name,
    });
    if (result['success'] == true) {
      _usersLoaded = false; // 强制下次刷新
      await loadUsers();
      return true;
    }
    _errorMessage = result['message'] ?? '创建失败';
    notifyListeners();
    return false;
  }

  Future<bool> updateUser(int id, Map<String, dynamic> data) async {
    final result = await ApiService.updateUser(id, data);
    if (result['success'] == true) {
      _usersLoaded = false;
      await loadUsers();
      return true;
    }
    _errorMessage = result['message'] ?? '更新失败';
    notifyListeners();
    return false;
  }

  Future<bool> deleteUser(int id) async {
    final result = await ApiService.deleteUser(id);
    if (result['success'] == true) {
      _usersLoaded = false;
      await loadUsers();
      return true;
    }
    _errorMessage = result['message'] ?? '删除失败';
    notifyListeners();
    return false;
  }

  void _saveToSession(String username) {
    _sessionHistory.remove(username);
    _sessionHistory.insert(0, username);
    if (_sessionHistory.length > 10) _sessionHistory.removeLast();
    notifyListeners();
  }
}
