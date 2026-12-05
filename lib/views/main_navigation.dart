// main_navigation.dart — Kerangka navigasi
// Header jam, empat tab, bottom sheet notifikasi, cek update.
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sensor_provider.dart';
import '../providers/history_provider.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import 'climate_dashboard_page.dart';
import 'model_3d_page.dart';
import 'history_page.dart';
import 'settings_page.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

// Kerangka navigasi: header dengan jam berjalan, empat tab
// (Realtime, Digital Twin, Riwayat, Pengaturan), dan bottom sheet notifikasi.
class _MainNavigationState extends State<MainNavigation>
    with TickerProviderStateMixin {
  int _selectedIndex = 0;
  Timer? _timer;
  late final ValueNotifier<DateTime> _timeNotifier;
  late final AnimationController _ambientController;
  late final AnimationController _tabTransitionController;
  late final Animation<double> _tabFade;
  late final Animation<Offset> _tabSlide;

  @override
  // Menyiapkan jam per detik, animasi ambient header, transisi tab, dan
  // pemeriksaan pembaruan otomatis 2 detik setelah layar tampil (agar tidak
  // bersaing dengan koneksi MQTT saat start).
  void initState() {
    super.initState();
    _timeNotifier = ValueNotifier<DateTime>(DateTime.now());
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    )..repeat();
    _tabTransitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..forward();
    _tabFade = CurvedAnimation(
      parent: _tabTransitionController,
      curve: Curves.easeOutCubic,
    );
    _tabSlide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _tabTransitionController,
        curve: Curves.easeOutCubic,
      ),
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        _timeNotifier.value = DateTime.now();
      }
    });

    // Check GitHub Releases for in-app OTA update smoothly on launch
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          UpdateService.checkAndPromptAutoUpdate(context);
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timeNotifier.dispose();
    _ambientController.dispose();
    _tabTransitionController.dispose();
    super.dispose();
  }

  // Format Indonesia: "Senin, 9 Okt 2026 • 14:05:33". Detik ikut ditampilkan
  // karena halaman ini adalah dashboard pemantauan langsung.
  String _formatDateTime(DateTime dt) {
    const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    final dayName = days[dt.weekday - 1];
    final monthName = months[dt.month - 1];
    final day = dt.day;
    final year = dt.year;
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    return '$dayName, $day $monthName $year • $hour:$minute:$second';
  }

  final List<String> _titles = const [
    'Monitoring Realtime',
    'Digital Twin 3D',
    'Riwayat Log',
    'Pengaturan',
  ];

  // Daftar notifikasi dari provider, terbaru di atas. Notifikasi kritis
  // disorot merah dan tidak hilang sampai pengguna membersihkannya.
  void _showNotificationSheet(BuildContext context, SensorProvider provider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusMd)),
      ),
      builder: (context) {
        return Consumer<SensorProvider>(
          builder: (context, p, child) {
            final list = p.notifications;
            return Container(
              padding: const EdgeInsets.all(AppSpacing.md + 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.notifications_active_outlined, color: AppColors.pharmaNavy),
                          const SizedBox(width: AppSpacing.sm),
                          Text('Notifikasi & Peringatan', style: AppTypography.subtitle),
                        ],
                      ),
                      if (list.isNotEmpty)
                        TextButton(
                          onPressed: () => p.clearNotifications(),
                          child: const Text('Hapus Semua', style: TextStyle(color: AppColors.alertRed)),
                        ),
                    ],
                  ),
                  const Divider(color: AppColors.containerLow),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.check_circle_outline, size: 48, color: AppColors.activeGreen),
                            SizedBox(height: AppSpacing.sm),
                            Text('Tidak Ada Peringatan Baru', style: AppTypography.subtitle),
                            Text('Sistem dan lingkungan gudang dalam kondisi aman.', style: AppTypography.caption),
                          ],
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (context, index) => const Divider(height: 1, color: AppColors.containerLow),
                        itemBuilder: (context, index) {
                          final item = list[index];
                          final timeStr = '${item.timestamp.hour.toString().padLeft(2, '0')}:${item.timestamp.minute.toString().padLeft(2, '0')}';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: item.isCritical ? AppColors.alertRed.withAlpha(30) : AppColors.warningAmber.withAlpha(30),
                              child: Icon(
                                item.isCritical ? Icons.warning_amber_rounded : Icons.info_outline,
                                color: item.isCritical ? AppColors.alertRed : AppColors.warningAmber,
                              ),
                            ),
                            title: Text(item.title, style: AppTypography.subtitle.copyWith(fontSize: 14)),
                            subtitle: Text(item.message, style: AppTypography.caption),
                            trailing: Text(timeStr, style: AppTypography.caption),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sensorProvider = Provider.of<SensorProvider>(context);
    final count = sensorProvider.notificationCount;
    final badgeText = count > 5 ? '5+' : '$count';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.pharmaNavy,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // Animated organic leaves & floating orbs matching Login Page header
            Positioned(
              top: -8,
              left: -8,
              right: 0,
              height: 150,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _ambientController,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _HeaderOrganicPainter(
                          progress: _ambientController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Header Bar (Login-page style deep teal with white text)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md + 4,
                    AppSpacing.sm + 4,
                    AppSpacing.md + 4,
                    AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm + 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(30),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withAlpha(45),
                            width: 1,
                          ),
                        ),
                        child: const Icon(
                          Icons.medical_services_outlined,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _titles[_selectedIndex],
                              style: AppTypography.heading.copyWith(
                                fontSize: 17,
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 2),
                            ValueListenableBuilder<DateTime>(
                              valueListenable: _timeNotifier,
                              builder: (context, currentTime, _) {
                                return Text(
                                  _formatDateTime(currentTime),
                                  style: AppTypography.caption.copyWith(
                                    color: Colors.white.withAlpha(210),
                                    fontSize: 11.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      GestureDetector(
                        onTap: () =>
                            _showNotificationSheet(context, sensorProvider),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm + 1),
                              decoration: BoxDecoration(
                                color: Colors.white.withAlpha(28),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withAlpha(45),
                                  width: 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.notifications_none_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                            if (count > 0)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.alertRed,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusPill,
                                    ),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.5,
                                    ),
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  child: Text(
                                    badgeText,
                                    textAlign: TextAlign.center,
                                    style: AppTypography.badge.copyWith(
                                      color: Colors.white,
                                      fontSize: 9,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Curved Rounded-Top Body Sheet (matching Login Page sheet)
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                      child: FadeTransition(
                        opacity: _tabFade,
                        child: SlideTransition(
                          position: _tabSlide,
                          child: IndexedStack(
                            index: _selectedIndex,
                            children: [
                              const ClimateDashboardPage(),
                              _selectedIndex == 1
                                  ? const Model3dPage()
                                  : const SizedBox.shrink(),
                              const HistoryPage(),
                              const SettingsPage(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        color: AppColors.background,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: _NotchedNavBar(
              selectedIndex: _selectedIndex,
              items: const [
                _NavItemData(
                  unselectedIcon: IconData(0xe0f2, fontFamily: 'PhosphorRegular'),
                  selectedPrimary: IconData(0xe0f3, fontFamily: 'PhosphorDuotone'),
                  selectedSecondary: IconData(0xe0f2, fontFamily: 'PhosphorDuotone'),
                  label: 'Realtime',
                ),
                _NavItemData(
                  unselectedIcon: IconData(0xe1da, fontFamily: 'PhosphorRegular'),
                  selectedPrimary: IconData(0xe1db, fontFamily: 'PhosphorDuotone'),
                  selectedSecondary: IconData(0xe1da, fontFamily: 'PhosphorDuotone'),
                  label: 'Model 3D',
                ),
                _NavItemData(
                  unselectedIcon: IconData(0xe156, fontFamily: 'PhosphorRegular'),
                  selectedPrimary: IconData(0xe157, fontFamily: 'PhosphorDuotone'),
                  selectedSecondary: IconData(0xe156, fontFamily: 'PhosphorDuotone'),
                  label: 'Riwayat',
                ),
                _NavItemData(
                  unselectedIcon: IconData(0xe272, fontFamily: 'PhosphorRegular'),
                  selectedPrimary: IconData(0xe273, fontFamily: 'PhosphorDuotone'),
                  selectedSecondary: IconData(0xe272, fontFamily: 'PhosphorDuotone'),
                  label: 'Pengaturan',
                ),
              ],
              onTap: _onNavTap,
            ),
          ),
        ),
      ),
    ),
  );
}

  void _onNavTap(int index) {
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
      _tabTransitionController.forward(from: 0.0);
      if (index == 0) {
        Provider.of<SensorProvider>(context, listen: false).refreshUserRole();
      } else if (index == 2) {
        final hp = Provider.of<HistoryProvider>(context, listen: false);
        if (hp.historyList.isEmpty || hp.errorMessage != null) {
          hp.fetchHistory();
        }
      }
    }
  }
}

class _NavItemData {
  final IconData unselectedIcon;
  final IconData selectedPrimary;
  final IconData selectedSecondary;
  final String label;

  const _NavItemData({
    required this.unselectedIcon,
    required this.selectedPrimary,
    required this.selectedSecondary,
    required this.label,
  });
}

// Ikon duotone Phosphor murni (lapisan isi transparan + garis luar solid)
// tanpa subclass IconData agar kompatibel penuh dengan Dart 3.13+.
class _DuotoneIcon extends StatelessWidget {
  final IconData primary;
  final IconData secondary;
  final double size;
  final Color primaryColor;
  final Color secondaryColor;
  final double secondaryOpacity;

  const _DuotoneIcon({
    super.key,
    required this.primary,
    required this.secondary,
    required this.size,
    required this.primaryColor,
    required this.secondaryColor,
    this.secondaryOpacity = 0.32,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: secondaryOpacity,
          child: Icon(secondary, size: size, color: secondaryColor),
        ),
        Icon(primary, size: size, color: primaryColor),
      ],
    );
  }
}

// Bilah navigasi bawah dengan lekukan cekung (concave notch) dan lingkaran
// ikon timbul yang meluncur mulus mengikuti tab aktif.
class _NotchedNavBar extends StatelessWidget {
  final int selectedIndex;
  final List<_NavItemData> items;
  final ValueChanged<int> onTap;

  const _NotchedNavBar({
    required this.selectedIndex,
    required this.items,
    required this.onTap,
  });

  static const double _totalHeight = 82.0;
  static const double _barTop = 20.0;
  static const double _circleRadius = 21.0;
  static const double _circleCenterY = 22.0;
  static const double _notchGap = 5.5;
  static const double _cornerRadius = 16.0;
  static const double _innerPad = 14.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _totalHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final usableWidth = width - (_innerPad * 2);
          final slotWidth = usableWidth / items.length;

          return TweenAnimationBuilder<double>(
            tween: Tween<double>(end: selectedIndex.toDouble()),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, animatedIndex, _) {
              final notchX = _innerPad + (animatedIndex + 0.5) * slotWidth;
              final activeItem = items[selectedIndex];

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Lapisan bilah putih dengan lekukan cekung presisi + bayangan lembut
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _NotchedNavBarPainter(
                        notchX: notchX,
                        barTop: _barTop,
                        notchRadius: _circleRadius + _notchGap,
                        circleCenterY: _circleCenterY,
                        cornerRadius: _cornerRadius,
                      ),
                    ),
                  ),

                  // Lingkaran putih timbul berisi ikon duotone Phosphor aktif
                  Positioned(
                    left: notchX - _circleRadius,
                    top: _circleCenterY - _circleRadius,
                    width: _circleRadius * 2,
                    height: _circleRadius * 2,
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.cardWhite,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.containerHigh.withAlpha(170),
                            width: 1.0,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x260E555A),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, anim) => ScaleTransition(
                              scale: CurvedAnimation(
                                parent: anim,
                                curve: Curves.easeOutBack,
                              ),
                              child: FadeTransition(opacity: anim, child: child),
                            ),
                            child: _DuotoneIcon(
                              key: ValueKey(selectedIndex),
                              primary: activeItem.selectedPrimary,
                              secondary: activeItem.selectedSecondary,
                              size: 24,
                              primaryColor: AppColors.pharmaNavy,
                              secondaryColor: AppColors.pharmaTeal,
                              secondaryOpacity: 0.34,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Area sentuh & label sejajar untuk seluruh tab
                  Positioned(
                    left: _innerPad,
                    right: _innerPad,
                    top: 0,
                    bottom: 0,
                    child: Row(
                      children: List.generate(items.length, (index) {
                        final item = items[index];
                        final isSelected = index == selectedIndex;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onTap(index),
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: _barTop + 8,
                                bottom: 10,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  AnimatedOpacity(
                                    opacity: isSelected ? 0.0 : 1.0,
                                    duration: const Duration(milliseconds: 160),
                                    child: AnimatedScale(
                                      scale: isSelected ? 0.6 : 1.0,
                                      duration: const Duration(milliseconds: 180),
                                      child: Icon(
                                        item.unselectedIcon,
                                        size: 22,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 200),
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 10.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? AppColors.textDark
                                          : AppColors.textMuted,
                                    ),
                                    child: Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _NotchedNavBarPainter extends CustomPainter {
  final double notchX;
  final double barTop;
  final double notchRadius;
  final double circleCenterY;
  final double cornerRadius;

  const _NotchedNavBarPainter({
    required this.notchX,
    required this.barTop,
    required this.notchRadius,
    required this.circleCenterY,
    required this.cornerRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = cornerRadius;

    // Geometri tangen C1 tepat antara tepi atas datar dan busur cekung konsentris
    final d0 = barTop - circleCenterY;
    final maxDx = math.min(notchX - r, (w - r) - notchX);
    final denom = 2.0 * (notchRadius - d0);
    final maxFillet = denom > 0
        ? (maxDx * maxDx - (notchRadius * notchRadius - d0 * d0)) / denom
        : 8.0;
    final fillet = maxFillet.clamp(2.0, 9.0);

    final dy = (barTop + fillet) - circleCenterY;
    final sumR = notchRadius + fillet;
    final dx = math.sqrt(math.max(0.0, sumR * sumR - dy * dy));
    final alpha = math.atan2(dy, dx);

    final leftFilletCenter = Offset(notchX - dx, barTop + fillet);
    final rightFilletCenter = Offset(notchX + dx, barTop + fillet);
    final notchCenter = Offset(notchX, circleCenterY);

    final path = Path()
      ..moveTo(r, barTop)
      ..lineTo(leftFilletCenter.dx, barTop)
      // Fillet masuk kiri (searah jarum jam dari atas menuju lengkung cekung)
      ..arcTo(
        Rect.fromCircle(center: leftFilletCenter, radius: fillet),
        -math.pi / 2,
        math.pi / 2 - alpha,
        false,
      )
      // Busur cekung konsentris mengelilingi lingkaran aktif (berlawanan jarum jam)
      ..arcTo(
        Rect.fromCircle(center: notchCenter, radius: notchRadius),
        math.pi - alpha,
        -(math.pi - 2 * alpha),
        false,
      )
      // Fillet keluar kanan (searah jarum jam kembali ke tepi atas)
      ..arcTo(
        Rect.fromCircle(center: rightFilletCenter, radius: fillet),
        math.pi + alpha,
        math.pi / 2 - alpha,
        false,
      )
      ..lineTo(w - r, barTop)
      ..arcToPoint(Offset(w, barTop + r), radius: Radius.circular(r))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, barTop + r)
      ..arcToPoint(Offset(r, barTop), radius: Radius.circular(r))
      ..close();

    // Bayangan halus bernuansa teal agar kontras lekukan terbaca di latar terang
    canvas.drawShadow(path, const Color(0x280E555A), 10.0, true);

    final fillPaint = Paint()
      ..color = AppColors.cardWhite
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final borderPaint = Paint()
      ..color = AppColors.containerHigh.withAlpha(150)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _NotchedNavBarPainter oldDelegate) =>
      oldDelegate.notchX != notchX ||
      oldDelegate.barTop != barTop ||
      oldDelegate.notchRadius != notchRadius;
}

// Lengkung organik di belakang header. Digambar manual supaya tidak perlu
// aset gambar dan tetap tajam di semua kepadatan layar.
class _HeaderOrganicPainter extends CustomPainter {
  final double progress;

  _HeaderOrganicPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final double angle = progress * 2 * math.pi;
    final double wave1 = math.sin(angle);
    final double wave2 = math.cos(angle);

    final leafMint = Paint()
      ..color = AppColors.pharmaTeal.withAlpha(95)
      ..style = PaintingStyle.fill;

    final leafSoft = Paint()
      ..color = Colors.white.withAlpha(20)
      ..style = PaintingStyle.fill;

    // Top-left organic leaf lobe
    final path1 = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(
        92 + wave1 * 10,
        4 + wave2 * 5,
        74 + wave2 * 8,
        52 + wave1 * 6,
      )
      ..quadraticBezierTo(
        50 + wave1 * 6,
        82 + wave2 * 6,
        0,
        68 + wave1 * 5,
      )
      ..close();
    canvas.drawPath(path1, leafMint);

    // Secondary soft lobe
    final path2 = Path()
      ..moveTo(0, 26 + wave2 * 3)
      ..quadraticBezierTo(
        64 + wave2 * 8,
        36 + wave1 * 6,
        44 + wave1 * 7,
        88 + wave2 * 6,
      )
      ..quadraticBezierTo(
        24 + wave2 * 5,
        106 + wave1 * 5,
        0,
        98 + wave2 * 4,
      )
      ..close();
    canvas.drawPath(path2, leafSoft);

    // Floating ambient orbs on the right side of header
    canvas.drawCircle(
      Offset(size.width * 0.82 + wave1 * 7, 28 + wave2 * 5),
      22 + wave1 * 2.5,
      leafSoft,
    );
    canvas.drawCircle(
      Offset(size.width * 0.66 - wave2 * 5, 54 + wave1 * 4),
      10 + wave2 * 1.5,
      leafMint,
    );
  }

  @override
  bool shouldRepaint(covariant _HeaderOrganicPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
