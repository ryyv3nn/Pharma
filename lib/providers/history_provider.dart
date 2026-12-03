// history_provider.dart - Riwayat telemetri
// Muat log (maks 20), status loading/error, ekspor CSV.
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/sensor_model.dart';
import '../services/api_service.dart';

// Menyimpan daftar log terbaru dan status muat untuk halaman Riwayat.
// Widget tidak boleh memanggil ApiService sendiri; semua akses data lewat sini.
class HistoryProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService();
  List<SensorModel> _allHistory = [];
  List<SensorModel> _historyList = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<SensorModel> get historyList => _historyList;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  // Mengembalikan maks 20 log terbaru sesuai filter zona (null = semua zona).
  List<SensorModel> historyForDevice(String? deviceId) {
    if (deviceId == null) return _historyList;
    final filtered = deviceId == 'device_2'
        ? _allHistory.where((e) => e.deviceId == 'device_2')
        : _allHistory.where((e) => e.deviceId != 'device_2');
    return filtered.take(20).toList();
  }

  // Memuat log pertama kali provider dibuat (saat aplikasi start).
  HistoryProvider() {
    fetchHistory();
  }

// Mengambil log dari backend dan mengubah state loading/error.
// Mengambil ulang log dari backend.
Future<void> fetchHistory() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final stopwatch = Stopwatch()..start();
    try {
      final result = await _apiService.fetchSensorHistory(limit: 100);
      _allHistory = result;
      // Batasi maksimal 20 log terbaru agar tampilan mobile tetap ringkas & cepat
      _historyList = result.length > 20 ? result.take(20).toList() : result;
      _errorMessage = null;
    } catch (e) {
      // Pesan error diterjemahkan ke bahasa manusia; pengguna tidak perlu melihat
      // detail exception.
      if (e is FormatException) {
        _errorMessage = 'Data riwayat tidak dapat dibaca. Coba muat ulang.';
      } else if (e.toString().contains('Sesi berakhir') || e.toString().contains('401')) {
        _errorMessage = 'Sesi login telah berakhir. Silakan login kembali.';
      } else if (e.toString().contains('Timeout') || e.toString().contains('waktu') || e.toString().contains('Waktu')) {
        _errorMessage = 'Waktu permintaan habis. Server merespons lambat.';
      } else {
        _errorMessage = 'Gagal terhubung ke server. Periksa koneksi ke host.';
      }
    } finally {
      final elapsed = stopwatch.elapsedMilliseconds;
      if (elapsed < 400) {
        await Future.delayed(Duration(milliseconds: 400 - elapsed));
      }
      _isLoading = false;
      notifyListeners();
    }
  }

  // Menulis seluruh log sesuai filter aktif ke berkas CSV di folder dokumen
  // aplikasi.
  Future<String?> exportToCsv({String? deviceId}) async {
    final targetList = historyForDevice(deviceId);
    if (targetList.isEmpty) {
      return null;
    }

    try {
      List<List<dynamic>> csvData = [
        ['No', 'Node', 'Suhu (°C)', 'Kelembapan (%)', 'Kadar Gas (PPM)', 'Cahaya (Lux)', 'Status Pintu', 'Status UV', 'Status', 'Waktu'],
        ...targetList.asMap().entries.map((entry) {
          final index = entry.key + 1;
          final item = entry.value;
          return [
            index,
            item.deviceId == 'device_2' ? 'Keamanan & UV (Node 2)' : 'Iklim & Udara (Node 1)',
            item.suhu,
            item.kelembapan,
            item.kadarGas,
            item.cahaya.round(),
            item.teksPintu,
            item.teksUv,
            item.status,
            item.waktu ?? '-',
          ];
        }),
      ];

      String csvString = const ListToCsvConverter().convert(csvData);
      final directory = await getApplicationDocumentsDirectory();
      final path = '${directory.path}/riwayat_pharma_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvString);

      return path;
    } catch (e) {
      throw Exception('Gagal melakukan export CSV: $e');
    }
  }
}
