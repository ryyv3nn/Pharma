// mqtt_service.dart — Koneksi MQTT
// Pilih host broker, subscribe telemetri, publish perintah aktuator.
import 'dart:convert';
import 'package:mqtt_client/mqtt_client.dart';
import '../models/sensor_model.dart';
import 'api_service.dart';
import 'mqtt_client_factory_io.dart'
    if (dart.library.js_interop) 'mqtt_client_factory_web.dart'
    if (dart.library.html) 'mqtt_client_factory_web.dart';
import 'storage_service.dart';

// Satu koneksi MQTT untuk seluruh aplikasi.
// Pilih host hidup, subscribe telemetri, publish perintah aktuator.
class MqttService {
  MqttClient? _client;
  Function(SensorModel)? onDataReceived;
  Function(Map<String, double>)? onThresholdsReceived;
  Function(bool)? onConnectionChanged;
  final StorageService _storageService = StorageService();
  final ApiService _apiService = ApiService();

  Function(bool)? get onStatusChanged => onConnectionChanged;
  set onStatusChanged(Function(bool)? callback) => onConnectionChanged = callback;

  bool _isConnecting = false;

  // Mengekstrak hostname murni dari input pengguna (mis. https://host:8001/ -> host).
  String _cleanHost(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final parsed = Uri.tryParse(trimmed.contains('://') ? trimmed : 'tcp://$trimmed');
    if (parsed != null && parsed.host.isNotEmpty) return parsed.host;
    return trimmed.split('/').first.split(':').first;
  }

  // Mencoba kandidat broker satu per satu hingga berhasil.
  Future<void> connect() async {
    if (_isConnecting) return;
    _isConnecting = true;
    try {
      await _connectInternal();
    } finally {
      _isConnecting = false;
    }
  }

  Future<void> _connectInternal() async {
    if (_client != null) {
      _client!.autoReconnect = false;
      try {
        _client!.disconnect();
      } catch (_) {}
      _client = null;
    }

    final savedHost = _cleanHost(await _storageService.getServerIp());
    final candidates = <String>{
      if (savedHost.isNotEmpty && savedHost != '172.197.249.136') savedHost,
      'api.pharma.web.id',
      '172.197.249.136',
    }.where((ip) => ip.isNotEmpty && ip != '192.168.1.100').toList();

    // Hanya probe LAN/API discovery jika kandidat utama gagal.
    Future<void> appendDiscoveredHost() async {
      final reachable = _cleanHost(await _apiService.resolveReachableIp());
      if (reachable.isNotEmpty && !candidates.contains(reachable)) {
        candidates.add(reachable);
      }
      for (final lan in const [
        '127.0.0.1',
        '192.168.253.238',
        '192.168.1.25',
        '192.168.33.10',
        '192.168.1.21',
        '192.168.137.1',
        '192.168.33.12',
      ]) {
        if (!candidates.contains(lan)) candidates.add(lan);
      }
    }

    var discoveredAppended = false;
    for (var i = 0; i < candidates.length; i++) {
      final serverIp = candidates[i];
      final clientId = 'flutter_pharma_${DateTime.now().millisecondsSinceEpoch}';
      final client = createMqttClient(serverIp, clientId);
      _client = client;

      final connMessage = MqttConnectMessage()
          .withClientIdentifier(clientId)
          .startClean()
          .withWillQos(MqttQos.atLeastOnce);

      client.connectionMessage = connMessage;

      try {
        await client.connect().timeout(const Duration(milliseconds: 6000));
      } catch (e) {
        client.autoReconnect = false;
        try {
          client.disconnect();
        } catch (_) {}
        if (!discoveredAppended && i == candidates.length - 1) {
          discoveredAppended = true;
          await appendDiscoveredHost();
        }
        continue;
      }

      if (client.connectionStatus?.state == MqttConnectionState.connected) {
        client.onDisconnected = () {
          if (_client == client) onConnectionChanged?.call(false);
        };
        client.onAutoReconnected = () {
          if (_client == client) onConnectionChanged?.call(true);
        };
        onConnectionChanged?.call(true);
        // Empat topik didukung untuk kompatibilitas: skema lama (pharma/sensor,
        // greenhouse/sensor) dan skema per-device (pharma/device1|device2/sensor).
        // QoS 0 dipilih karena telemetri dikirim periodik; paket hilang akan digantikan
        // pembacaan berikutnya dan latensi lebih penting daripada jaminan kirim.
        _client!.subscribe('pharma/sensor', MqttQos.atMostOnce);
        _client!.subscribe('greenhouse/sensor', MqttQos.atMostOnce);
        _client!.subscribe('pharma/device1/sensor', MqttQos.atMostOnce);
        _client!.subscribe('pharma/device2/sensor', MqttQos.atMostOnce);
        _client!.subscribe('vaksin/dev1/sensor', MqttQos.atMostOnce);
        _client!.subscribe('vaksin/dev2/sensor', MqttQos.atMostOnce);
        _client!.subscribe('pharma/config/thresholds', MqttQos.atMostOnce);

        _client!.updates?.listen((List<MqttReceivedMessage<MqttMessage>> messages) {
          final recMess = messages[0].payload as MqttPublishMessage;
          final topic = messages[0].topic;
          final payload = MqttPublishPayload.bytesToStringAsString(recMess.payload.message);
          try {
            final jsonMap = jsonDecode(payload) as Map<String, dynamic>;
            if (topic == 'pharma/config/thresholds') {
              final tMin = (jsonMap['temp_min'] as num?)?.toDouble();
              final tMax = (jsonMap['temp_max'] as num?)?.toDouble();
              final hMin = (jsonMap['hum_min'] as num?)?.toDouble();
              final hMax = (jsonMap['hum_max'] as num?)?.toDouble();
              final gMax = (jsonMap['gas_max'] as num?)?.toDouble();
              if (tMin != null && tMax != null && hMin != null && hMax != null && gMax != null) {
                onThresholdsReceived?.call({
                  'tempMin': tMin,
                  'tempMax': tMax,
                  'humidityMin': hMin,
                  'humidityMax': hMax,
                  'gasMax': gMax,
                });
              }
              return;
            }
            // device_id ditentukan dari nama topik lebih dulu, lalu dari field payload.
            // Payload lama tidak selalu menyertakan device_id, sehingga topik menjadi
            // sumber kebenaran.
            String inferredDeviceId = 'device_1';
            final rawDevId = (jsonMap['device_id'] ?? '').toString().toLowerCase();
            if (topic.contains('device2') || rawDevId.contains('device_2') || rawDevId.contains('device2') || rawDevId.contains('dev2') || rawDevId == '2') {
              inferredDeviceId = 'device_2';
            }
            // Payload rusak diabaikan diam-diam: satu pesan cacat tidak boleh mematikan
            // aliran telemetri.
            final sensorModel = SensorModel.fromJson(jsonMap, defaultDeviceId: inferredDeviceId);
            onDataReceived?.call(sensorModel);
          } catch (_) {}
        });
        return;
      } else {
        client.autoReconnect = false;
        try {
          client.disconnect();
        } catch (_) {}
        if (!discoveredAppended && i == candidates.length - 1) {
          discoveredAppended = true;
          await appendDiscoveredHost();
        }
      }
    }

    onConnectionChanged?.call(false);
  }

  // Mengirim perintah aktuator dalam bentuk JSON.
  void publish(String topic, String message) {
    if (_client != null && _client!.connectionStatus?.state == MqttConnectionState.connected) {
      final builder = MqttClientPayloadBuilder();
      builder.addString(message);
      _client!.publishMessage(topic, MqttQos.atMostOnce, builder.payload!);
    }
  }

  // Menutup koneksi dan memberi sinyal ke UI bahwa status menjadi offline.
  void disconnect() {
    _client?.autoReconnect = false;
    _client?.disconnect();
    onConnectionChanged?.call(false);
  }
}
