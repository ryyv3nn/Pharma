// update_service.dart — Pembaruan aplikasi
// Cek GitHub Releases, unduh APK, serahkan ke installer Android.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../widgets/app_toast.dart';

// Hasil pemeriksaan pembaruan. hasUpdate hanya true bila versi GitHub lebih
// baru DAN aset APK tersedia.
class AppUpdateInfo {
  final bool hasUpdate;
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String downloadUrl;
  final int apkSize;
  final String? errorMessage;

  AppUpdateInfo({
    required this.hasUpdate,
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.apkSize,
    this.errorMessage,
  });
}

// Pemeriksa pembaruan lewat GitHub Releases.
// Versi lebih baru -> unduh APK -> serahkan ke installer Android.
class UpdateService {
  static const String _repo = 'ryyv3nn/Pharma';
  static const String _latestReleaseApi =
      'https://api.github.com/repos/$_repo/releases/latest';
  static const String _latestReleaseWeb =
      'https://github.com/$_repo/releases/latest';

  static bool _hasPromptedThisSession = false;

  // Fallback tanpa batas rate-limit API GitHub: ikuti redirect halaman web
  // /releases/latest untuk mendapatkan tag terbaru dan tautan aset APK.
  static Future<AppUpdateInfo?> _checkViaWebRedirect(String currentVer) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(_latestReleaseWeb))
        ..followRedirects = false
        ..headers['User-Agent'] = 'PharmaMedic-App';
      final streamed = await client.send(req).timeout(const Duration(seconds: 10));
      final location = streamed.headers['location'] ?? '';
      await streamed.stream.drain<void>();

      final tagMatch = RegExp(r'/releases/tag/([^/?#]+)').firstMatch(location);
      if (tagMatch == null) return null;

      final fullTag = tagMatch.group(1)!;
      final rawTag = fullTag.replaceFirst(RegExp(r'^v'), '');
      String downloadUrl =
          'https://github.com/$_repo/releases/download/$fullTag/Pharma-$fullTag.apk';

      // Ambil nama aset .apk aktual dari halaman expanded_assets bila tersedia.
      try {
        final assetsRes = await client
            .get(
              Uri.parse('https://github.com/$_repo/releases/expanded_assets/$fullTag'),
              headers: {'User-Agent': 'PharmaMedic-App'},
            )
            .timeout(const Duration(seconds: 8));
        if (assetsRes.statusCode == 200) {
          final apkMatch = RegExp(r'href="([^"]+\.apk)"').firstMatch(assetsRes.body);
          if (apkMatch != null) {
            final href = apkMatch.group(1)!;
            downloadUrl = href.startsWith('http') ? href : 'https://github.com$href';
          }
        }
      } catch (_) {}

      final isNewer = _isVersionNewer(rawTag, currentVer);
      return AppUpdateInfo(
        hasUpdate: isNewer && downloadUrl.isNotEmpty,
        currentVersion: currentVer,
        latestVersion: rawTag.isNotEmpty ? rawTag : currentVer,
        releaseNotes: 'Pembaruan versi v$rawTag tersedia untuk diunduh.',
        downloadUrl: downloadUrl,
        apkSize: 0,
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  // / Check GitHub Releases for newer version
  // Membaca rilis terbaru dari GitHub API, dengan fallback web redirect agar
  // tidak gagal oleh HTTP 403 rate-limit API GitHub di jaringan Wi-Fi bersama.
  static Future<AppUpdateInfo> checkForUpdate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVer = packageInfo.version; // e.g. "1.0.20"
    String apiError = 'periksa koneksi internet';

    try {
      final response = await http
          .get(
            Uri.parse(_latestReleaseApi),
            headers: {
              'Accept': 'application/vnd.github.v3+json',
              'User-Agent': 'PharmaMedic-App/$currentVer',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawTag = (data['tag_name'] as String? ?? '')
            .replaceFirst(RegExp(r'^v'), '');
        final body = data['body'] as String? ?? 'Pembaruan aplikasi Pharma.';
        final assets = data['assets'] as List<dynamic>? ?? [];

        String downloadUrl = '';
        int size = 0;
        for (final asset in assets) {
          final name = asset['name'] as String? ?? '';
          if (name.endsWith('.apk')) {
            downloadUrl = asset['browser_download_url'] as String? ?? '';
            size = (asset['size'] as num?)?.toInt() ?? 0;
            break;
          }
        }

        final bool isNewer = _isVersionNewer(rawTag, currentVer);

        return AppUpdateInfo(
          hasUpdate: isNewer && downloadUrl.isNotEmpty,
          currentVersion: currentVer,
          latestVersion: rawTag.isNotEmpty ? rawTag : currentVer,
          releaseNotes: body,
          downloadUrl: downloadUrl,
          apkSize: size,
        );
      } else {
        apiError = 'HTTP ${response.statusCode}';
      }
    } catch (_) {
      apiError = 'Koneksi ke server pembaruan gagal';
    }

    // Fallback tanpa rate-limit API GitHub
    final webFallback = await _checkViaWebRedirect(currentVer);
    if (webFallback != null) return webFallback;

    return AppUpdateInfo(
      hasUpdate: false,
      currentVersion: currentVer,
      latestVersion: currentVer,
      releaseNotes: '',
      downloadUrl: '',
      apkSize: 0,
      errorMessage: 'Gagal memeriksa pembaruan ($apiError).',
    );
  }

  // / Semver compare
  // Perbandingan numerik per komponen (mayor.minor.patch), bukan leksikal:
  // "1.0.10" dianggap lebih baru dari "1.0.9".
  static bool _isVersionNewer(String latest, String current) {
    try {
      final lParts = latest.split('.').map(int.parse).toList();
      final cParts = current.split('.').map(int.parse).toList();

      for (int i = 0; i < 3; i++) {
        final l = i < lParts.length ? lParts[i] : 0;
        final c = i < cParts.length ? cParts[i] : 0;
        if (l > c) return true;
        if (l < c) return false;
      }
      return false;
    } catch (_) {
      return latest != current && latest.isNotEmpty;
    }
  }

  // / Automatically prompt user if update is available (once per app launch)
  // Dipanggil sekali per peluncuran aplikasi; _hasPromptedThisSession mencegah
  // dialog muncul berulang saat pengguna berpindah halaman.
  static Future<void> checkAndPromptAutoUpdate(BuildContext context) async {
    if (_hasPromptedThisSession) return;
    _hasPromptedThisSession = true;

    final info = await checkForUpdate();
    if (info.hasUpdate && context.mounted) {
      showUpdateDialog(context, info);
    }
  }

  // / Show the styled update modal
  // Bottom sheet pembaruan. Ditutup dengan menggeser ke bawah agar pengguna
  // bisa menunda tanpa kehilangan konteks layar.
  static void showUpdateDialog(BuildContext context, AppUpdateInfo info) {
    showModalBottomSheet(
      context: context,
      isDismissible: true,
      backgroundColor: AppColors.cardWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => _UpdateDialogContent(info: info),
    );
  }
}

class _UpdateDialogContent extends StatefulWidget {
  final AppUpdateInfo info;

  const _UpdateDialogContent({required this.info});

  @override
  State<_UpdateDialogContent> createState() => _UpdateDialogContentState();
}

class _UpdateDialogContentState extends State<_UpdateDialogContent> {
  static const MethodChannel _installerChannel =
      MethodChannel('com.example.smart_greenhouse_pbl/installer');

  bool _isDownloading = false;
  bool _isReadyToInstall = false;
  double _progress = 0.0;
  String _statusText = '';

  Future<void> _openDirectDownload() async {
    final uri = Uri.parse(widget.info.downloadUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _triggerNativeInstall() async {
    try {
      await _installerChannel.invokeMethod('installApk', {
        'fileName': 'Pharma_update.apk',
      });
    } catch (_) {}
  }

  // Mengunduh APK ke cache lalu menyerahkannya ke installer Android lewat
  // MethodChannel native. Progres unduhan ditampilkan di dalam dialog.
  Future<void> _startDownloadAndInstall() async {
    try {
      final canInstall = await _installerChannel
          .invokeMethod<bool>('canRequestPackageInstalls');
      if (canInstall == false) {
        if (mounted) {
          setState(() {
            _statusText =
                'Aktifkan izin "Pasang aplikasi tidak dikenal", lalu tekan Perbarui Sekarang lagi.';
          });
          AppToast.info(
            context,
            'Izinkan instalasi dari sumber ini, lalu kembali ke aplikasi.',
          );
        }
        await _installerChannel.invokeMethod('openInstallPermissionSettings');
        return;
      }
    } catch (_) {}

    setState(() {
      _isDownloading = true;
      _isReadyToInstall = false;
      _progress = 0.05;
      _statusText = 'Mempersiapkan unduhan...';
    });

    try {
      OtaUpdate()
          .execute(
            widget.info.downloadUrl,
            destinationFilename: 'Pharma_update.apk',
            androidProviderAuthority: 'com.example.smart_greenhouse_pbl.ota_update_provider',
          )
          .listen(
        (OtaEvent event) {
          if (!mounted) return;
          switch (event.status) {
            case OtaStatus.DOWNLOADING:
              setState(() {
                final percent = int.tryParse(event.value ?? '0') ?? 0;
                _progress = (percent / 100.0).clamp(0.0, 1.0);
                if (percent >= 100) {
                  _isReadyToInstall = true;
                  _statusText = 'Unduhan selesai (100%). Membuka installer...';
                } else {
                  _statusText = 'Mengunduh pembaruan ($percent%)...';
                }
              });
              break;
            case OtaStatus.INSTALLING:
              setState(() {
                _progress = 1.0;
                _isReadyToInstall = true;
                _statusText = 'Membuka installer paket aplikasi...';
              });
              break;
            case OtaStatus.INSTALLATION_DONE:
              if (mounted) Navigator.pop(context);
              break;
            case OtaStatus.ALREADY_RUNNING_ERROR:
              setState(() {
                _isDownloading = false;
                _statusText = 'Pembaruan sedang berjalan di latar belakang.';
              });
              break;
            case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
              setState(() {
                _isDownloading = false;
                _statusText = 'Izin instalasi aplikasi tidak dikenal belum diaktifkan.';
              });
              _installerChannel.invokeMethod('openInstallPermissionSettings');
              AppToast.error(
                context,
                'Aktifkan izin pasang aplikasi tidak dikenal untuk Pharma',
              );
              break;
            case OtaStatus.INSTALLATION_ERROR:
            case OtaStatus.INTERNAL_ERROR:
            default:
              setState(() {
                _isDownloading = false;
                _statusText = 'Gagal memasang otomatis (${event.value}). Tekan Pasang Sekarang.';
              });
              _triggerNativeInstall();
              break;
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() {
              _isDownloading = false;
              _statusText = 'Error pembaruan: $e';
            });
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _statusText = 'Gagal: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sizeLabel = widget.info.apkSize > 0
        ? ' (${(widget.info.apkSize / (1024 * 1024)).toStringAsFixed(1)} MB)'
        : '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md + 4,
        AppSpacing.lg,
        AppSpacing.lg + 4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.containerHigh,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: AppColors.pharmaNavy.withAlpha(20),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: const Icon(
                  Icons.system_update_rounded,
                  color: AppColors.pharmaNavy,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pembaruan Tersedia',
                      style: AppTypography.subtitle.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.pharmaNavy,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Versi v${widget.info.latestVersion}$sizeLabel • Aktif: v${widget.info.currentVersion}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.inputBg,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: AppColors.containerLow),
            ),
            constraints: const BoxConstraints(maxHeight: 130),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Text(
                widget.info.releaseNotes.isNotEmpty
                    ? widget.info.releaseNotes
                    : 'Peningkatan performa, perbaikan tampilan, dan stabilitas telemetri.',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md + 4),
          if (_isDownloading) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 8,
                backgroundColor: AppColors.containerLow,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.pharmaNavy,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _statusText,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
            ),
            if (_isReadyToInstall) ...[
              const SizedBox(height: AppSpacing.sm),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.activeGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
                onPressed: _triggerNativeInstall,
                icon: const Icon(Icons.install_mobile_rounded, size: 18),
                label: const Text(
                  'Pasang Pembaruan Sekarang',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Center(
              child: TextButton.icon(
                onPressed: _openDirectDownload,
                icon: const Icon(Icons.open_in_browser_rounded, size: 15),
                label: const Text('Unduh via Browser jika installer tidak muncul', style: TextStyle(fontSize: 11)),
                style: TextButton.styleFrom(foregroundColor: AppColors.pharmaNavy),
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textMuted,
                      side: const BorderSide(color: AppColors.containerHigh),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Nanti Saja'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.pharmaNavy,
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                    ),
                    onPressed: _startDownloadAndInstall,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text(
                      'Perbarui Sekarang',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton.icon(
                onPressed: _openDirectDownload,
                icon: const Icon(Icons.open_in_browser_rounded, size: 14),
                label: const Text('Unduh manual file APK via Browser', style: TextStyle(fontSize: 11)),
                style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
