// history_provider.dart - Riwayat telemetri
// Muat log (maks 20), status loading/error, ekspor CSV.
import 'dart:async';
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
  bool _isSilentFetching = false;
  Timer? _autoRefreshTimer;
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

  // Auto-refresh senyap tiap 6 detik tanpa memicu shimmer/kedip.
  void startAutoRefresh() {
    _autoRefreshTimer ??= Timer.periodic(const Duration(seconds: 6), (_) {
      fetchHistory(silent: true);
    });
  }

  void stopAutoRefresh() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }

  @override
  void dispose() {
    stopAutoRefresh();
    super.dispose();
  }

  bool _isSameHistory(List<SensorModel> a, List<SensorModel> b) {
    if (a.length != b.length) return false;
    if (a.isEmpty) return true;
    final fa = a.first;
    final fb = b.first;
    final la = a.last;
    final lb = b.last;
    return fa.waktu == fb.waktu &&
        fa.deviceId == fb.deviceId &&
        fa.suhu == fb.suhu &&
        fa.status == fb.status &&
        la.waktu == lb.waktu;
  }

  // Mengambil ulang log dari backend. Mode silent tidak memunculkan skeleton
  // dan hanya memicu rebuild bila ada catatan baru.
  Future<void> fetchHistory({bool silent = false}) async {
    if (silent) {
      if (_isLoading || _isSilentFetching) return;
      _isSilentFetching = true;
    } else {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    final stopwatch = Stopwatch()..start();
    try {
      final result = await _apiService.fetchSensorHistory(limit: 100);
      final nextList = result.length > 20 ? result.take(20).toList() : result;
      final changed = !_isSameHistory(_historyList, nextList);
      _allHistory = result;
      _historyList = nextList;
      _errorMessage = null;
      if (silent && changed) {
        notifyListeners();
      }
    } catch (e) {
      if (!silent || _historyList.isEmpty) {
        if (e is FormatException) {
          _errorMessage = 'Data riwayat tidak dapat dibaca. Coba muat ulang.';
        } else if (e.toString().contains('Sesi berakhir') || e.toString().contains('401')) {
          _errorMessage = 'Sesi login telah berakhir. Silakan login kembali.';
        } else if (e.toString().contains('Timeout') || e.toString().contains('waktu') || e.toString().contains('Waktu')) {
          _errorMessage = 'Waktu permintaan habis. Server merespons lambat.';
        } else {
          _errorMessage = 'Gagal terhubung ke server. Periksa koneksi ke host.';
        }
        if (silent) notifyListeners();
      }
    } finally {
      if (silent) {
        _isSilentFetching = false;
      } else {
        final elapsed = stopwatch.elapsedMilliseconds;
        if (elapsed < 400) {
          await Future.delayed(Duration(milliseconds: 400 - elapsed));
        }
        _isLoading = false;
        notifyListeners();
      }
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
