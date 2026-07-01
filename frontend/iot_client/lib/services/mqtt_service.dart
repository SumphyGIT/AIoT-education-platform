import 'dart:async';
import 'dart:convert';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

class MqttService {
  MqttServerClient? _client;
  String _broker = 'localhost';
  int _port = 1883;
  bool _connected = false;

  final StreamController<Map<String, dynamic>> _dataController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get dataStream => _dataController.stream;
  bool get isConnected => _connected;

  Future<void> connect({String broker = 'localhost', int port = 1883}) async {
    _broker = broker;
    _port = port;
    _client = MqttServerClient(broker, 'flutter_iot_client_${DateTime.now().millisecondsSinceEpoch}');
    _client!.port = port;
    _client!.keepAlivePeriod = 30;
    _client!.onConnected = _onConnected;
    _client!.onDisconnected = _onDisconnected;
    _client!.onSubscribed = _onSubscribed;
    _client!.logging(on: false);

    final connMessage = MqttConnectMessage()
        .withClientIdentifier('flutter_iot_client')
        .startClean()
        .keepAliveFor(30);
    _client!.connectionMessage = connMessage;

    try {
      await _client!.connect();
    } catch (e) {
      _connected = false;
    }
  }

  void _onConnected() {
    _connected = true;
    subscribe('iot/#');
  }

  void _onDisconnected() {
    _connected = false;
  }

  void _onSubscribed(String topic) {
    _client!.updates!.listen((List<MqttReceivedMessage<MqttMessage>> messages) {
      for (final msg in messages) {
        final payload = msg.payload as MqttPublishMessage;
        final messageStr = String.fromCharCodes(payload.payload.message);
        try {
          final json = jsonDecode(messageStr);
          _dataController.add({
            'topic': msg.topic,
            'data': json,
          });
        } catch (_) {}
      }
    });
  }

  void subscribe(String topic) {
    _client?.subscribe(topic, MqttQos.atLeastOnce);
  }

  void publish(String topic, Map<String, dynamic> data) {
    final payload = MqttClientPayloadBuilder()
      ..addString(jsonEncode(data));
    _client?.publishMessage(topic, MqttQos.atLeastOnce, payload.payload!);
  }

  void disconnect() {
    _client?.disconnect();
    _connected = false;
  }
}
