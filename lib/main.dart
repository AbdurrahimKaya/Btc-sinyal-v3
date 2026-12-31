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
      summary: summary,
      score: score,
    );
  }
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  String timeframe = '15m';
  List<Candle> candles = [];
  bool candlesLoading = false;
  String candleError = '';
  Timer? candleTimer;
  int tab = 0;

  double? price;
  double? change;
  double? high;
  double? low;

  bool loading = true;
  bool connected = false;
  String error = '';
  Timer? refreshTimer;
  bool requestInProgress = false;

  @override
  void initState() {
    super.initState();
    refreshAll();

    candleTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => loadCandles(),
    );

    refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => loadMarketData(),
    );
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    candleTimer?.cancel();
    super.dispose();
  }

  Future<void> loadMarketData() async {
    if (requestInProgress) return;
    requestInProgress = true;

    try {
      final uri = Uri.parse(
        'https://fapi.binance.com/fapi/v1/ticker/24hr?symbol=BTCUSDT',
      );

      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw Exception('Sunucu yanıtı: ${response.statusCode}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (!mounted) return;

      setState(() {
        price = double.parse(data['lastPrice'].toString());
        change = double.parse(data['priceChangePercent'].toString());
        high = double.parse(data['highPrice'].toString());
        low = double.parse(data['lowPrice'].toString());
        connected = true;
        loading = false;
        error = '';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        connected = false;
        loading = false;
        error = 'Bağlantı bekleniyor';
      });
    } finally {
      requestInProgress = false;
    }
  }

  Future<void> loadCandles() async {
    if (candlesLoading) return;

    setState(() {
      candlesLoading = true;
      candleError = '';
    });

    try {
      final url = Uri.parse(
        'https://fapi.binance.com/fapi/v1/klines'
        '?symbol=BTCUSDT&interval=$timeframe&limit=80',
      );

      final response = await http
          .get(url)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw Exception('Binance veri hatası: ${response.statusCode}');
      }

      final List<dynamic> data = jsonDecode(response.body) as List<dynamic>;

      final loadedCandles = data
          .map((item) => Candle.fromJson(item as List<dynamic>))
          .toList();

      if (!mounted) return;

      setState(() {
        candles = loadedCandles;
        candleError = '';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        candleError = 'Mum verileri yüklenemedi';
      });
    } finally {
      if (mounted) {
        setState(() {
          candlesLoading = false;
        });
      }
    }
  }

  Future<void> refreshAll() async {
    await Future.wait([loadMarketData(), loadCandles()]);
  }

  String money(double? value) {
    if (value == null) return '--';
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final snap = TechnicalSnapshot.fromCandles(candles);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: gold,
          backgroundColor: panel,
          onRefresh: refreshAll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 20),
            children: [
              header(),
              market(),
              timeButtons(),
              chart(),
              direction(snap),
              indicators(snap),
              liquidation(snap),
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'BTC SİNYAL • EĞİTİM VE PİYASA ANALİZİ',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 9),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: panel,
        indicatorColor: gold.withValues(alpha: 0.15),
        selectedIndex: tab,
        onDestinationSelected: (value) {
          setState(() => tab = value);
          if (value != 0) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Bu bölüm sonraki aşamada hazırlanacak.'),
              ),
            );
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Panel',
          ),
          NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            label: 'Sinyaller',
          ),
          NavigationDestination(
            icon: Icon(Icons.waterfall_chart),
            label: 'Likidasyon',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Ayarlar',
          ),
        ],
      ),
    );
  }

  Widget header() {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: gold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.currency_bitcoin,
              color: gold,
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BTC SİNYAL',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                Text(
                  'PRO ANALİZ PLATFORMU',
                  style: TextStyle(color: muted, fontSize: 9),
                ),
              ],
            ),
          ),
          Text(
            connected ? '● CANLI' : '● BAĞLANIYOR',
            style: TextStyle(
              color: connected ? green : gold,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget market() {
    final changeColor = (change ?? 0) >= 0 ? green : red;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A2637), panel],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.currency_bitcoin, color: gold, size: 28),
              SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BTC / USDT',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'BINANCE FUTURES',
                    style: TextStyle(color: muted, fontSize: 9),
                  ),
                ],
              ),
              Spacer(),
              Text(
                'USDⓈ-M',
                style: TextStyle(color: muted, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 25),
          const Text(
            'ANLIK BTC FİYATI',
            style: TextStyle(color: muted, fontSize: 10),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  loading && price == null
                      ? 'Yükleniyor...'
                      : '${money(price)} USDT',
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (change != null)
                Text(
                  '${change! >= 0 ? '+' : ''}${change!.toStringAsFixed(2)}%',
                  style: TextStyle(
                    color: changeColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            connected
                ? 'Binance Futures verisi alınıyor'
                : error.isNotEmpty
                    ? error
                    : 'Binance bağlantısı kuruluyor',
            style: TextStyle(
              color: connected ? green : gold,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 20),
          const Divider(color: Colors.white12),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Info(
                  label: '24S DEĞİŞİM',
                  value: change == null
                      ? '--'
                      : '${change!.toStringAsFixed(2)}%',
                  color: changeColor,
                ),
              ),
              Expanded(
                child: Info(
                  label: '24S YÜKSEK',
                  value: money(high),
                  color: green,
                ),
              ),
              Expanded(
                child: Info(
                  label: '24S DÜŞÜK',
                  value: money(low),
                  color: red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: refreshAll,
              icon: const Icon(Icons.refresh, size: 16, color: gold),
              label: const Text(
                'YENİLE',
                style: TextStyle(color: gold, fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget timeButtons() {
    const times = ['1m', '5m', '15m', '1h', '4h', '1d', '1M'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: times.map((item) {
          final active = timeframe == item;
          return GestureDetector(
            onTap: () {
              setState(() => timeframe = item);
              loadCandles();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: active ? gold : panel,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                item,
                style: TextStyle(
                  color: active ? Colors.black : muted,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget chart() {
    final statusText = candleError.isNotEmpty
        ? candleError
        : candles.isEmpty
            ? 'Mum verileri yükleniyor...'
            : 'Binance Futures canlı mum grafiği (${candles.length} mum)';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'FİYAT GRAFİĞİ',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                timeframe,
                style: const TextStyle(color: gold),
              ),
            ],
          ),
          const SizedBox(height: 15),
          SizedBox(
            height: 180,
            width: double.infinity,
            child: CustomPaint(painter: ChartPainter(candles)),
          ),
          const SizedBox(height: 12),
          Text(
            statusText,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: candleError.isNotEmpty ? red : muted,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }

  Widget direction(TechnicalSnapshot snap) {
    final isLong = snap.bias == 'LONG';
    final isShort = snap.bias == 'SHORT';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
