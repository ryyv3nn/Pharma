// biometric_service.dart — Login biometrik
// Membuka token tersimpan; bukan pengganti autentikasi server.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:local_auth/local_auth.dart';

// Pembungkus local_auth. Biometrik hanya membuka sesi yang tokennya sudah
// tersimpan di perangkat; bukan pengganti autentikasi server.
class BiometricService {
  final LocalAuthentication _auth = LocalAuthentication();

  // True bila perangkat punya sensor dan sudah mendaftarkan biometrik.
  // Di web atau perangkat tanpa hardware/plugin, kembalikan false dengan aman.
  Future<bool> isDeviceSupported() async {
    if (kIsWeb) return false;
    try {
      final bool canCheck = await _auth.canCheckBiometrics;
      final bool isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  // Daftar jenis biometrik terdaftar (sidik jari, wajah, iris) untuk
  // menyesuaikan ikon dan teks di halaman login.
  Future<List<BiometricType>> getAvailableBiometrics() async {
    if (kIsWeb) return <BiometricType>[];
    try {
      return await _auth.getAvailableBiometrics();
    } catch (_) {
      return <BiometricType>[];
    }
  }

  // Menampilkan dialog biometrik sistem.
  Future<bool> authenticate({
    String reason = 'Verifikasi biometrik untuk akses sistem gudang farmasi',
  }) async {
    if (kIsWeb) return false;
    try {
      final supported = await isDeviceSupported();
      if (!supported) return false;

      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
