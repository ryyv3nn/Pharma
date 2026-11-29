// sensor_trend_chart.dart — Grafik tren
// Suhu/kelembapan/gas; downsample 48 titik, garis ambang.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../models/sensor_model.dart';
import '../theme/app_theme.dart';

enum ChartMetric { suhu, kelembapan, gas, cahaya }

// Grafik tren suhu, kelembapan, atau gas dari log riwayat.
// Data diurutkan, dipadatkan ke 48 titik, lalu dihaluskan; garis ambang ditandai.
class SensorTrendChart extends StatefulWidget {
  final List<SensorModel> historyData;
  final double tempMin;
  final double tempMax;
  final double humidityMin;
  final double humidityMax;
  final double gasMax;
  final bool isVaccineRack;
  final bool isMultiZone;

  const SensorTrendChart({
    super.key,
    required this.historyData,
    this.tempMin = 2.0,
    this.tempMax = 8.0,
    this.humidityMin = 30.0,
    this.humidityMax = 50.0,
    this.gasMax = 50.0,
    this.isVaccineRack = true,
    this.isMultiZone = false,
  });

  @override
  State<SensorTrendChart> createState() => _SensorTrendChartState();
}

class _SensorTrendChartState extends State<SensorTrendChart> {
  ChartMetric _selectedMetric = ChartMetric.suhu;

  Color get _metricColor {
    switch (_selectedMetric) {
      case ChartMetric.suhu:
        return AppColors.tempRed;
      case ChartMetric.kelembapan:
        return AppColors.humidityBlue;
      case ChartMetric.gas:
        return AppColors.warningAmber;
      case ChartMetric.cahaya:
        return const Color(0xFFEA580C);
    }
  }

  String get _metricUnit {
    switch (_selectedMetric) {
      case ChartMetric.suhu:
        return '°C';
      case ChartMetric.kelembapan:
        return '%';
      case ChartMetric.gas:
        return 'PPM';
      case ChartMetric.cahaya:
        return 'Lux';
    }
  }

  double _extractValue(SensorModel model) {
    switch (_selectedMetric) {
      case ChartMetric.suhu:
        return model.suhu;
      case ChartMetric.kelembapan:
        return model.kelembapan;
      case ChartMetric.gas:
        return model.kadarGas;
      case ChartMetric.cahaya:
        return model.cahaya;
    }
  }

  double? get _upperThreshold {
    switch (_selectedMetric) {
      case ChartMetric.suhu:
        return widget.tempMax;
      case ChartMetric.kelembapan:
        return widget.humidityMax;
      case ChartMetric.gas:
        return widget.gasMax;
      case ChartMetric.cahaya:
        return 300.0;
    }
  }

  double? get _lowerThreshold {
    switch (_selectedMetric) {
      case ChartMetric.suhu:
        return widget.tempMin;
      case ChartMetric.kelembapan:
        return widget.humidityMin;
      case ChartMetric.gas:
        return null;
      case ChartMetric.cahaya:
        return null;
    }
  }

  // Garis referensi bawah selalu ada agar keempat tab punya bingkai Maks/Min
  // yang sama. Untuk gas/cahaya tidak ada ambang bawah medis.
  double get _lowerReferenceLine {
    switch (_selectedMetric) {
      case ChartMetric.suhu:
        return widget.tempMin;
      case ChartMetric.kelembapan:
        return widget.humidityMin;
      case ChartMetric.gas:
        return 5.0;
      case ChartMetric.cahaya:
        return 0.0;
    }
  }

  static const int _maxPoints = 48;

  // Mengurutkan log dari terlama ke terbaru untuk sumbu X (kiri -> kanan).
  List<SensorModel> _prepareChronological(List<SensorModel> raw) {
    final indexed = raw.reversed.toList().asMap().entries.toList();
    indexed.sort((a, b) {
      final ta = DateTime.tryParse((a.value.waktu ?? '').trim());
      final tb = DateTime.tryParse((b.value.waktu ?? '').trim());
      if (ta != null && tb != null) {
        final cmp = ta.compareTo(tb);
        if (cmp != 0) return cmp;
      }
      return a.key.compareTo(b.key);
    });
    return indexed.map((e) => e.value).toList();
  }

  // / Gabungkan data mentah ke maksimal [maxPoints] titik (rata-rata per bucket).
  // Menggabungkan titik per bucket (rata-rata) sampai maksimal 48 titik.
  // Tujuan: kurva tetap terbaca dan render tetap ringan walau log ratusan baris.
  List<SensorModel> _downsample(List<SensorModel> src, int maxPoints) {
    if (src.length <= maxPoints) return src;
    final out = <SensorModel>[];
    final size = src.length / maxPoints;
    for (int b = 0; b < maxPoints; b++) {
      final start = (b * size).floor();
      final end = ((b + 1) * size).floor().clamp(start + 1, src.length);
      final bucket = src.sublist(start, end);
      double avg(double Function(SensorModel) f) =>
          bucket.map(f).reduce((a, c) => a + c) / bucket.length;
      out.add(bucket.last.copyWith(
        suhu: avg((e) => e.suhu),
        kelembapan: avg((e) => e.kelembapan),
        kadarGas: avg((e) => e.kadarGas),
        cahaya: avg((e) => e.cahaya),
      ));
    }
    return out;
  }

  // / Haluskan gelombang kurva agar tidak patah/lancip tajam.
  // Penghalusan 3-titik (0.22 / 0.56 / 0.22) untuk meredam lonjakan sensor
  // tunggal. Titik ujung memakai bobot berbeda agar tidak turun ke nol.
  List<double> _smoothSeries(List<double> vals) {
    if (vals.length < 3) return vals;
    final out = List<double>.filled(vals.length, 0.0);
    out[0] = (vals[0] * 0.75) + (vals[1] * 0.25);
    for (int i = 1; i < vals.length - 1; i++) {
      out[i] = (vals[i - 1] * 0.22) + (vals[i] * 0.56) + (vals[i + 1] * 0.22);
    }
    final last = vals.length - 1;
    out[last] = (vals[last - 1] * 0.25) + (vals[last] * 0.75);
    return out;
  }

  bool _isValAnomalous(double val) {
    if (_upperThreshold != null && val > _upperThreshold!) return true;
    if (_lowerThreshold != null && val < _lowerThreshold!) return true;
    return false;
  }

  // Evaluasi anomali per item; pada mode gabungan, tiap titik dicek memakai
  // standar zonanya sendiri agar data Ruang Steril (15-25 C) tidak dianggap bahaya.
  bool _isModelAnomalous(SensorModel model) {
    if (!widget.isMultiZone ||
        _selectedMetric == ChartMetric.gas ||
        _selectedMetric == ChartMetric.cahaya) {
      return _isValAnomalous(_extractValue(model));
    }
    final isSterile = model.deviceId == 'device_2';
    if (_selectedMetric == ChartMetric.suhu) {
      final minT = isSterile ? 15.0 : widget.tempMin;
      final maxT = isSterile ? 25.0 : widget.tempMax;
      return model.suhu < minT || model.suhu > maxT;
    }
    final minH = isSterile ? 45.0 : widget.humidityMin;
    final maxH = isSterile ? 60.0 : widget.humidityMax;
    return model.kelembapan < minH || model.kelembapan > maxH;
  }

  String _extractTimeLabel(SensorModel item, {required bool includeSeconds}) {
    final timeStr = item.waktu ?? '';
    final parts = timeStr.split(' ');
    final timePart = parts.length > 1 ? parts[1] : timeStr;
    if (includeSeconds && timePart.length >= 8) {
      return timePart.substring(0, 8);
    }
    if (timePart.length >= 5) {
      return timePart.substring(0, 5);
    }
    return timePart;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.historyData.isEmpty) {
      return const SizedBox.shrink();
    }

    final orderedItems = _prepareChronological(widget.historyData);
    final items = _downsample(orderedItems, _maxPoints);
    final rawVals = items.map(_extractValue).toList();
    final smoothVals = _smoothSeries(rawVals);

    final spots = <FlSpot>[];
    double minVal = double.infinity;
    double maxVal = -double.infinity;

    for (int i = 0; i < smoothVals.length; i++) {
      final val = smoothVals[i];
      spots.add(FlSpot(i.toDouble(), val));
      if (val < minVal) minVal = val;
      if (val > maxVal) maxVal = val;
      if (rawVals[i] < minVal) minVal = rawVals[i];
      if (rawVals[i] > maxVal) maxVal = rawVals[i];
    }

    // Mode gabungan hanya menggambar garis batas pada Gas & Cahaya karena batas
    // suhu/kelembapan Rak Vaksin (2-8 C) berbeda dengan Ruang Steril (15-25 C).
    final bool showRangeThresholds = !widget.isMultiZone ||
        _selectedMetric == ChartMetric.gas ||
        _selectedMetric == ChartMetric.cahaya;

    double effectiveMin = showRangeThresholds && _lowerReferenceLine < minVal
        ? _lowerReferenceLine
        : minVal;
    double effectiveMax = showRangeThresholds &&
            _upperThreshold != null &&
            _upperThreshold! > maxVal
        ? _upperThreshold!
        : maxVal;

    // Tentukan interval sumbu Y yang rapi (termasuk rentang Lux 0-500)
    final double span = (effectiveMax - effectiveMin).abs();
    double yInterval = 5.0;
    if (span <= 8) {
      yInterval = 1.0;
    } else if (span <= 18) {
      yInterval = 2.0;
    } else if (span <= 40) {
      yInterval = 5.0;
    } else if (span <= 100) {
      yInterval = 20.0;
    } else if (span <= 250) {
      yInterval = 50.0;
    } else {
      yInterval = 100.0;
    }

    // Bulatkan chartMinY ke bawah dan chartMaxY ke atas mengikuti interval
    // agar tick tidak menumpuk di tepi atas/bawah.
    double chartMinY = (effectiveMin / yInterval).floor() * yInterval;
    double chartMaxY = (effectiveMax / yInterval).ceil() * yInterval;

    // Tambah satu step margin jika terlalu mepet dengan batas
    if ((chartMaxY - effectiveMax).abs() < 0.001) {
      chartMaxY += yInterval;
    }
    if ((effectiveMin - chartMinY).abs() < 0.001 && chartMinY > 0) {
      chartMinY = (chartMinY - yInterval).clamp(0.0, double.infinity);
    }
    if (minVal >= 0 && chartMinY < 0) {
      chartMinY = 0;
    }

    // Pilih indeks label X yang merata dan selalu menyertakan titik paling awal & terbaru.
    final Set<int> labelIndices = {};
    if (items.length <= 4) {
      for (int i = 0; i < items.length; i++) {
        labelIndices.add(i);
      }
    } else {
      for (int k = 0; k < 4; k++) {
        labelIndices.add((k * (items.length - 1) / 3).round());
      }
    }
    final bool showSeconds = items.length > 1 &&
        _extractTimeLabel(items.first, includeSeconds: false) ==
            _extractTimeLabel(items.last, includeSeconds: false);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.cardWhite,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.containerLow, width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140E555A),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _metricColor.withAlpha(25),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Icon(Icons.show_chart_rounded, color: _metricColor, size: 20),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Text(
                    'Grafik Tren Sensor',
                    style: AppTypography.subtitle,
                  ),
                ],
              ),
              Text(
                '${items.length} Titik Data',
                style: AppTypography.caption,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          // Metric Selector Segmented Box
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.inputBg,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: AppColors.containerLow, width: 0.8),
            ),
            child: Row(
              children: [
                _buildSegmentItem('Suhu', ChartMetric.suhu),
                _buildSegmentItem('Lembap', ChartMetric.kelembapan),
                _buildSegmentItem('Gas', ChartMetric.gas),
                _buildSegmentItem('Cahaya', ChartMetric.cahaya),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          // Threshold Limit Indicator Banner
          Builder(
            builder: (context) {
              final anomalousCount = items.where(_isModelAnomalous).length;
              final String bannerText;
              if (!showRangeThresholds) {
                bannerText = anomalousCount > 0
                    ? '$anomalousCount Anomali • Gabungan 2 Zona'
                    : 'Normal • Gabungan Rak Vaksin & Ruang Steril';
              } else {
                final String rangeText = _lowerThreshold != null
                    ? '${_lowerThreshold!.toStringAsFixed(0)}–${_upperThreshold!.toStringAsFixed(0)} $_metricUnit'
                    : '< ${_upperThreshold!.toStringAsFixed(0)} $_metricUnit';
                bannerText = anomalousCount > 0
                    ? '$anomalousCount Anomali • Batas Standar $rangeText'
                    : 'Normal • Seluruh Titik Dalam Batas $rangeText';
              }

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: (anomalousCount > 0 ? AppColors.alertRed : AppColors.activeGreen).withAlpha(16),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: (anomalousCount > 0 ? AppColors.alertRed : AppColors.activeGreen).withAlpha(50),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      anomalousCount > 0 ? Icons.warning_amber_rounded : Icons.verified_user_outlined,
                      size: 15,
                      color: anomalousCount > 0 ? AppColors.alertRed : AppColors.activeGreen,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        bannerText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: anomalousCount > 0 ? AppColors.alertRed : AppColors.pharmaNavy,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          // FlChart LineChart (diberi padding kanan/atas agar label waktu & kurva tidak terpotong)
          Padding(
            padding: const EdgeInsets.only(right: 14, top: 6),
            child: SizedBox(
              height: 210,
              child: LineChart(
                LineChartData(
                  clipData: const FlClipData.all(),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      if (showRangeThresholds && _upperThreshold != null)
                        HorizontalLine(
                          y: _upperThreshold!,
                          color: AppColors.alertRed.withAlpha(220),
                          strokeWidth: 1.5,
                          dashArray: [6, 4],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            padding: const EdgeInsets.only(right: 6, bottom: 2),
                            style: const TextStyle(
                              color: AppColors.alertRed,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                            labelResolver: (line) =>
                                'Maks (${line.y.toStringAsFixed(0)} $_metricUnit)',
                          ),
                        ),
                      if (showRangeThresholds && _lowerReferenceLine > 0)
                        HorizontalLine(
                          y: _lowerReferenceLine,
                          color: const Color(0xFF0284C7),
                          strokeWidth: 1.3,
                          dashArray: [6, 4],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            padding: const EdgeInsets.only(right: 6, bottom: 2),
                            style: const TextStyle(
                              color: Color(0xFF0284C7),
                              fontSize: 9.0,
                              fontWeight: FontWeight.w700,
                            ),
                            labelResolver: (line) =>
                                'Min (${line.y.toStringAsFixed(0)} $_metricUnit)',
                          ),
                        ),
                    ],
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: yInterval,
                    getDrawingHorizontalLine: (value) => const FlLine(
                      color: Color(0xFFF1F5F9),
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        interval: yInterval,
                        getTitlesWidget: (value, meta) {
                          if (value <= meta.min + 0.01 || value >= meta.max - 0.01) {
                            return const SizedBox.shrink();
                          }
                          final remainder = (value / yInterval).round() * yInterval;
                          if ((value - remainder).abs() > 0.05) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Text(
                              value.toStringAsFixed(0),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        interval: 1.0,
                        getTitlesWidget: (value, meta) {
                          final idx = value.round();
                          if ((value - idx).abs() > 0.05 ||
                              !labelIndices.contains(idx) ||
                              idx < 0 ||
                              idx >= items.length) {
                            return const SizedBox.shrink();
                          }
                          final displayTime = _extractTimeLabel(
                            items[idx],
                            includeSeconds: showSeconds,
                          );
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              displayTime,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                borderData: FlBorderData(show: false),
                minX: items.length == 1 ? -0.5 : -0.25,
                maxX: items.length == 1
                    ? 0.5
                    : ((items.length - 1).toDouble() + 0.25).clamp(0.0, 1000.0),
                minY: chartMinY,
                maxY: chartMaxY,
                lineTouchData: LineTouchData(
                  getTouchedSpotIndicator: (barData, spotIndexes) {
                    return spotIndexes.map((index) {
                      return TouchedSpotIndicatorData(
                        FlLine(
                          color: _metricColor.withAlpha(90),
                          strokeWidth: 1.2,
                          dashArray: [4, 4],
                        ),
                        FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, idx) =>
                              FlDotCirclePainter(
                            radius: 4.0,
                            color: _metricColor,
                            strokeWidth: 2,
                            strokeColor: Colors.white,
                          ),
                        ),
                      );
                    }).toList();
                  },
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (touchedSpot) => AppColors.pharmaNavy,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final idx = spot.spotIndex;
                        final rawVal = (idx >= 0 && idx < rawVals.length)
                            ? rawVals[idx]
                            : spot.y;
                        return LineTooltipItem(
                          '${rawVal.toStringAsFixed(1)} $_metricUnit',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.35,
                    preventCurveOverShooting: true,
                    color: _metricColor,
                    barWidth: 2.6,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          _metricColor.withAlpha(45),
                          _metricColor.withAlpha(0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }

  // Tab metrik. Lebar dibagi rata dan teks dipusatkan agar ketiganya sejajar.
  Widget _buildSegmentItem(String label, ChartMetric metric) {
    final isSelected = _selectedMetric == metric;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedMetric = metric),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.pharmaNavy : Colors.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : AppColors.textMuted,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}
