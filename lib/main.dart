import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const BtcSignalApp());

const bg = Color(0xFF080B12);
const panel = Color(0xFF111722);
const gold = Color(0xFFF0B90B);
const green = Color(0xFF00C087);
const red = Color(0xFFF6465D);
const muted = Color(0xFF8993A4);

class BtcSignalApp extends StatelessWidget {
  const BtcSignalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BTC Sinyal',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(primary: gold),
      ),
      home: const Dashboard(),
    );
  }
}

class Candle {
  final double open;
  final double high;
  final double low;
  final double close;

  const Candle({
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  factory Candle.fromJson(List<dynamic> json) {
    return Candle(
      open: double.parse(json[1].toString()),
      high: double.parse(json[2].toString()),
      low: double.parse(json[3].toString()),
      close: double.parse(json[4].toString()),
    );
  }
}

class TechnicalSnapshot {
  final double? rsi14;
  final double? ema9;
  final double? ema21;
  final double? macdLine;
  final double? macdSignal;
  final double? bbUpper;
  final double? bbMiddle;
  final double? bbLower;
  final String bias;
  final String summary;
  final double score;

  const TechnicalSnapshot({
    required this.rsi14,
    required this.ema9,
    required this.ema21,
    required this.macdLine,
    required this.macdSignal,
    required this.bbUpper,
    required this.bbMiddle,
    required this.bbLower,
    required this.bias,
    required this.summary,
    required this.score,
  });

  static List<double> _emaSeries(List<double> values, int period) {
    if (values.isEmpty || values.length < period) return [];
    final k = 2.0 / (period + 1);
    double seed = 0;
    for (int i = 0; i < period; i++) {
      seed += values[i];
    }
    double ema = seed / period;
    final series = <double>[ema];
    for (int i = period; i < values.length; i++) {
      ema = values[i] * k + ema * (1 - k);
      series.add(ema);
    }
    return series;
  }

  static double? _calcRsi(List<double> closes, int period) {
    if (closes.length <= period) return null;
    double gains = 0;
    double losses = 0;
    for (int i = 1; i <= period; i++) {
      final diff = closes[i] - closes[i - 1];
      if (diff >= 0) {
        gains += diff;
      } else {
        losses += -diff;
      }
    }
    double avgGain = gains / period;
    double avgLoss = losses / period;

    for (int i = period + 1; i < closes.length; i++) {
      final diff = closes[i] - closes[i - 1];
      final gain = diff > 0 ? diff : 0.0;
      final loss = diff < 0 ? -diff : 0.0;
      avgGain = (avgGain * (period - 1) + gain) / period;
      avgLoss = (avgLoss * (period - 1) + loss) / period;
    }

    if (avgLoss == 0) return 100;
    final rs = avgGain / avgLoss;
    return 100 - (100 / (1 + rs));
  }

  factory TechnicalSnapshot.fromCandles(List<Candle> candles) {
    if (candles.length < 26) {
      return const TechnicalSnapshot(
        rsi14: null,
        ema9: null,
        ema21: null,
        macdLine: null,
        macdSignal: null,
        bbUpper: null,
        bbMiddle: null,
        bbLower: null,
        bias: 'BEKLEMEDE',
        summary: 'Yeterli mum verisi bekleniyor',
        score: 0,
      );
    }

    final closes = candles.map((c) => c.close).toList();
    final lastClose = closes.last;

    final rsi = _calcRsi(closes, 14);
    final ema9Series = _emaSeries(closes, 9);
    final ema21Series = _emaSeries(closes, 21);
    final ema9 = ema9Series.isNotEmpty ? ema9Series.last : null;
    final ema21 = ema21Series.isNotEmpty ? ema21Series.last : null;

    final ema12Series = _emaSeries(closes, 12);
    final ema26Series = _emaSeries(closes, 26);
    double? macdLine;
    double? macdSignal;
    if (ema12Series.isNotEmpty && ema26Series.isNotEmpty) {
      final offset = ema12Series.length - ema26Series.length;
      final macdSeries = <double>[];
      for (int i = 0; i < ema26Series.length; i++) {
        macdSeries.add(ema12Series[i + offset] - ema26Series[i]);
      }
      macdLine = macdSeries.last;
      final sigSeries = _emaSeries(macdSeries, 9);
      if (sigSeries.isNotEmpty) {
        macdSignal = sigSeries.last;
      }
    }

    double? bbUpper;
    double? bbMiddle;
    double? bbLower;
    if (closes.length >= 20) {
      final window = closes.sublist(closes.length - 20);
      final mean = window.reduce((a, b) => a + b) / window.length;
      double variance = 0;
      for (final v in window) {
        final d = v - mean;
        variance += d * d;
      }
      final stdDev = math.sqrt(variance / window.length);
      bbMiddle = mean;
      bbUpper = mean + 2 * stdDev;
      bbLower = mean - 2 * stdDev;
    }

    double score = 0;
    if (ema9 != null && ema21 != null) {
      score += ema9 >= ema21 ? 1.5 : -1.5;
    }
    if (macdLine != null && macdSignal != null) {
      score += macdLine >= macdSignal ? 1.0 : -1.0;
    }
    if (rsi != null) {
      if (rsi < 30) {
        score += 1.5;
      } else if (rsi > 70) {
        score -= 1.5;
      } else if (rsi > 52) {
        score += 0.5;
      } else if (rsi < 48) {
        score -= 0.5;
      }
    }
    if (bbLower != null && bbUpper != null) {
      if (lastClose <= bbLower) {
        score += 0.8;
      } else if (lastClose >= bbUpper) {
        score -= 0.8;
      }
    }

    String bias = 'NÖTR';
    String summary = 'Momentum dengeli';
    if (score >= 1.5) {
      bias = 'LONG';
      summary = 'Alıcı baskısı ve pozitif trend';
    } else if (score <= -1.5) {
      bias = 'SHORT';
      summary = 'Satıcı baskısı ve negatif trend';
    }

    return TechnicalSnapshot(
      rsi14: rsi,
      ema9: ema9,
      ema21: ema21,
      macdLine: macdLine,
      macdSignal: macdSignal,
      bbUpper: bbUpper,
      bbMiddle: bbMiddle,
      bbLower: bbLower,
      bias: bias,
            children: [
              const Expanded(
                child: Text(
                  'PİYASA YÖNÜ',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
              Text(
                '${snap.bias} • ${snap.score >= 0 ? '+' : ''}${snap.score.toStringAsFixed(1)}',
                style: TextStyle(
                  color: isLong ? green : isShort ? red : gold,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DirectionCard(
                  title: 'LONG',
                  subtitle: isLong ? snap.summary : 'Destek / onay bekleniyor',
                  color: green,
                  icon: Icons.trending_up,
                  highlighted: isLong,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DirectionCard(
                  title: 'SHORT',
                  subtitle: isShort ? snap.summary : 'Direnç / onay bekleniyor',
                  color: red,
                  icon: Icons.trending_down,
                  highlighted: isShort,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget indicators(TechnicalSnapshot snap) {
    final rsiText =
        snap.rsi14 == null ? '--' : snap.rsi14!.toStringAsFixed(1);
    final rsiDetail = snap.rsi14 == null
        ? 'Göreceli güç endeksi'
        : snap.rsi14! >= 70
            ? 'Aşırı alım bölgesi'
            : snap.rsi14! <= 30
                ? 'Aşırı satım bölgesi'
                : 'Nötr / momentum bölgesi';

    final macdText = (snap.macdLine == null || snap.macdSignal == null)
        ? '--'
        : '${snap.macdLine! >= 0 ? '+' : ''}${snap.macdLine!.toStringAsFixed(1)}';
    final macdDetail = (snap.macdLine == null || snap.macdSignal == null)
        ? 'Trend ve momentum'
        : snap.macdLine! >= snap.macdSignal
            ? 'Sinyal çizgisi üzerinde (Pozitif)'
            : 'Sinyal çizgisi altında (Negatif)';

    final emaText = (snap.ema9 == null || snap.ema21 == null)
        ? '--'
        : '${money(snap.ema9)} / ${money(snap.ema21)}';
    final emaDetail = (snap.ema9 == null || snap.ema21 == null)
        ? 'Üssel hareketli ortalama'
        : snap.ema9! >= snap.ema21
            ? 'EMA 9 > EMA 21 (Yükseliş)'
            : 'EMA 9 < EMA 21 (Düşüş)';

    final bbText = (snap.bbLower == null || snap.bbUpper == null)
        ? '--'
        : '${money(snap.bbLower)} - ${money(snap.bbUpper)}';
    final bbDetail = snap.bbMiddle == null
        ? 'Volatilite analizi'
        : 'Orta bant: ${money(snap.bbMiddle)}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TEKNİK ANALİZ',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Indicator(
            title: 'RSI (14)',
            detail: rsiDetail,
            value: rsiText,
            valueColor: snap.rsi14 == null
                ? gold
                : snap.rsi14! >= 70
                    ? red
                    : snap.rsi14! <= 30
                        ? green
                        : gold,
          ),
          Indicator(
            title: 'MACD',
            detail: macdDetail,
            value: macdText,
            valueColor: (snap.macdLine != null &&
                    snap.macdSignal != null &&
                    snap.macdLine! >= snap.macdSignal)
                ? green
                : red,
          ),
          Indicator(
            title: 'EMA 9 / 21',
            detail: emaDetail,
            value: emaText,
            valueColor: (snap.ema9 != null &&
                    snap.ema21 != null &&
                    snap.ema9! >= snap.ema21)
                ? green
                : red,
          ),
          Indicator(
            title: 'Bollinger Bands',
            detail: bbDetail,
            value: bbText,
            valueColor: gold,
          ),
        ],
      ),
    );
  }

  Widget liquidation(TechnicalSnapshot snap) {
    final longPressure = snap.score < 0
        ? 'Yüksek Risk'
        : snap.score > 0
            ? 'Düşük / Dengeli'
            : 'Bekleniyor';
    final shortPressure = snap.score > 0
        ? 'Yüksek Risk'
        : snap.score < 0
            ? 'Düşük / Dengeli'
            : 'Bekleniyor';

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LİKİDASYON AKIŞI',
            style: TextStyle(
              color: gold,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Info(
                  label: 'LONG LİKİDASYON',
                  value: longPressure,
                  color: green,
                ),
              ),
              Expanded(
                child: Info(
                  label: 'SHORT LİKİDASYON',
                  value: shortPressure,
                  color: red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Not: Gerçek zamanlı order-book/forceOrder akışı henüz bağlı değil; yön baskısı mum göstergelerinden türetilmiştir.',
            style: TextStyle(color: muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class Info extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const Info({
    super.key,
    required this.label,
    required this.value,
    this.color = muted,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 8)),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

class DirectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color color;
  final IconData icon;
  final bool highlighted;

  const DirectionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.icon,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: highlighted ? color.withValues(alpha: 0.10) : panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: highlighted ? 0.85 : 0.35),
          width: highlighted ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 25),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(color: muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class Indicator extends StatelessWidget {
  final String title;
  final String detail;
  final String value;
  final Color valueColor;

  const Indicator({
    super.key,
    required this.title,
    required this.detail,
    this.value = '--',
    this.valueColor = gold,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.analytics_outlined, color: gold),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  detail,
                  style: const TextStyle(color: muted, fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class ChartPainter extends CustomPainter {
  final List<Candle> candles;

  const ChartPainter(this.candles);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 1;

    for (int i = 0; i < 5; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    if (candles.isEmpty) return;

    double minLow = candles.first.low;
    double maxHigh = candles.first.high;
    for (final c in candles) {
      if (c.low < minLow) minLow = c.low;
      if (c.high > maxHigh) maxHigh = c.high;
    }

    final range = (maxHigh - minLow) == 0 ? 1.0 : (maxHigh - minLow);
    final stepX = size.width / candles.length;
    final bodyWidth = math.max(1.5, stepX * 0.62);

    double toY(double price) =>
        size.height - ((price - minLow) / range) * size.height;

    for (int i = 0; i < candles.length; i++) {
      final c = candles[i];
      final centerX = i * stepX + stepX / 2;
      final isBull = c.close >= c.open;
      final color = isBull ? green : red;

      final wickPaint = Paint()
        ..color = color
        ..strokeWidth = 1.1;

      canvas.drawLine(
        Offset(centerX, toY(c.high)),
        Offset(centerX, toY(c.low)),
        wickPaint,
      );

      final topY = toY(math.max(c.open, c.close));
      final bottomY = toY(math.min(c.open, c.close));
      final rectHeight = math.max(1.5, bottomY - topY);

      final bodyPaint = Paint()..color = color;
      canvas.drawRect(
        Rect.fromLTWH(centerX - bodyWidth / 2, topY, bodyWidth, rectHeight),
        bodyPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ChartPainter oldDelegate) {
    return oldDelegate.candles != candles;
  }
}
