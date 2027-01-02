
import 'dart:async';
import 'dart:convert';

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
List<double> calculateEMA(List<Candle> candles, int period) {
  if (candles.isEmpty) return [];

  final multiplier = 2 / (period + 1);
  final emaValues = <double>[];

  double previousEMA = candles.first.close;
  emaValues.add(previousEMA);

  for (int i = 1; i < candles.length; i++) {
    final currentEMA =
        (candles[i].close - previousEMA) * multiplier + previousEMA;

    emaValues.add(currentEMA);
    previousEMA = currentEMA;
  }

  return emaValues;
}
double calculateRSI(List<Candle> candles, int period) {
  if (candles.length <= period) return 0;

  double gains = 0;
  double losses = 0;

  for (int i = 1; i <= period; i++) {
    final difference =
        candles[i].close - candles[i - 1].close;

    if (difference > 0) {
      gains += difference;
    } else {
      losses += difference.abs();
    }
  }

  double averageGain = gains / period;
  double averageLoss = losses / period;

  if (averageLoss == 0) return 100;

  final rs = averageGain / averageLoss;
  return 100 - (100 / (1 + rs));
}
class MacdData {
  final double macd;
  final double signal;
  final double histogram;

  const MacdData({
    required this.macd,
    required this.signal,
    required this.histogram,
  });
}

List<double> calculateSeriesEMA(List<double> values, int period) {
  if (values.isEmpty) return [];

  final multiplier = 2 / (period + 1);
  final result = <double>[];

  double previous = values.first;
  result.add(previous);

  for (int i = 1; i < values.length; i++) {
    previous = (values[i] - previous) * multiplier + previous;
    result.add(previous);
  }

  return result;
}

MacdData calculateMACD(List<Candle> candles) {
  if (candles.length < 35) {
    return const MacdData(
      macd: 0,
      signal: 0,
      histogram: 0,
    );
  }

  final closes = candles.map((c) => c.close).toList();

  final ema12 = calculateSeriesEMA(closes, 12);
  final ema26 = calculateSeriesEMA(closes, 26);

  final macdValues = <double>[];

  for (int i = 0; i < closes.length; i++) {
    macdValues.add(ema12[i] - ema26[i]);
  }

  final signalValues = calculateSeriesEMA(macdValues, 9);

  final macd = macdValues.last;
  final signal = signalValues.last;

  return MacdData(
    macd: macd,
    signal: signal,
    histogram: macd - signal,
  );
}
class Dashboard extends StatefulWidget {
  const Dashboard({super.key});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  String timeframe = '15m';

  final List<String> timeframes = [
    '1m', '5m', '15m', '1h', '4h', '1d', '1M',
  ];

  List<Candle> candles = [];
  bool candlesLoading = false;
  List<double> ema9 = [];
  List<double> ema21 = [];
  double rsi = 0;
  MacdData macdData = const MacdData(
  macd: 0,
  signal: 0,
  histogram: 0,
);
  String candleError = '';
  Timer? candleTimer;
  int candleRequestId = 0;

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

    loadMarketData();
    loadCandles();

    refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => loadMarketData(),
    );

    candleTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => loadCandles(),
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
    } catch (e) {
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
    final currentRequest = ++candleRequestId;
    final selectedTimeframe = timeframe;

    if (mounted) {
      setState(() {
        candlesLoading = true;
        candleError = '';
      });
    }

    try {
      final url = Uri.parse(
        'https://fapi.binance.com/fapi/v1/klines'
        '?symbol=BTCUSDT&interval=$selectedTimeframe&limit=80',
      );

      final response = await http
          .get(url)
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('Binance veri hatası: ${response.statusCode}');
      }

      final List<dynamic> data = jsonDecode(response.body);

      final loadedCandles = data
          .map((item) => Candle.fromJson(item as List<dynamic>))
          .toList();

      if (!mounted || currentRequest != candleRequestId) return;

      setState(() {
  candles = loadedCandles;

  ema9 = calculateEMA(candles, 9);
  ema21 = calculateEMA(candles, 21);
  rsi = calculateRSI(candles, 14);
  macdData = calculateMACD(candles);

  candlesLoading = false;
  candleError = '';
});
    } catch (e) {
      if (!mounted || currentRequest != candleRequestId) return;

      setState(() {
        candlesLoading = false;
        candleError = 'Mum verileri yüklenemedi';
      });
    }
  }

  String money(double? value) {
    if (value == null) return '--';
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: gold,
          backgroundColor: panel,
          onRefresh: () async {
            await Future.wait([
              loadMarketData(),
              loadCandles(),
            ]);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 20),
            children: [
              header(),
              market(),
              timeButtons(),
              chart(),
              direction(),
              indicators(),
              liquidation(),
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
                content: Text(
                  'Bu bölüm sonraki aşamada hazırlanacak.',
                ),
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
              onPressed: loadMarketData,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: timeframes.map((item) {
            final active = timeframe == item;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () {
                  if (timeframe == item) return;

                  setState(() {
                    timeframe = item;
                    candles = [];
                  });

                  loadCandles();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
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
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget chart() {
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
                style: const TextStyle(
                  color: gold,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          SizedBox(
            height: 210,
            width: double.infinity,
            child: candles.isNotEmpty
                ? CustomPaint(
                    painter: CandlePainter(
  candles: candles,
  ema9: ema9,
  ema21: ema21,
),
                  )
                : Center(
                    child: Text(
                      candlesLoading
                          ? 'Mum verileri yükleniyor...'
                          : candleError.isNotEmpty
                              ? candleError
                              : 'Grafik verisi bekleniyor',
                      style: const TextStyle(
                        color: muted,
                        fontSize: 11,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.circle, color: green, size: 8),
              const SizedBox(width: 5),
              const Text(
                'Yükseliş',
                style: TextStyle(color: muted, fontSize: 9),
              ),
              const SizedBox(width: 18),
              const Icon(Icons.circle, color: red, size: 8),
              const SizedBox(width: 5),
              const Text(
                'Düşüş',
                style: TextStyle(color: muted, fontSize: 9),
              ),
              const Spacer(),
              Text(
                '${candles.length} mum',
                style: const TextStyle(color: muted, fontSize: 9),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget direction() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PİYASA YÖNÜ',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DirectionCard(
                  title: 'LONG',
                  subtitle: 'Analiz bekleniyor',
                  color: green,
                  icon: Icons.trending_up,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DirectionCard(
                  title: 'SHORT',
                  subtitle: 'Analiz bekleniyor',
                  color: red,
                  icon: Icons.trending_down,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget indicators() {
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
          const Indicator(
            title: 'RSI (14)',
            detail: 'Göreceli güç endeksi',
          ),
          Indicator(
  title: 'RSI (14)',
  detail: 'Göreceli güç endeksi',
  value: rsi.toStringAsFixed(2),
),
          Indicator(
  title: 'MACD',
  detail: 'Trend ve momentum',
  value: 'MACD: ${macdData.macd.toStringAsFixed(2)} | '
      'Sinyal: ${macdData.signal.toStringAsFixed(2)} | '
      'Hist: ${macdData.histogram.toStringAsFixed(2)}',
),
          Indicator(
  title: 'EMA 9 / 21',
  detail: 'Üssel hareketli ortalama',
  value: ema9.isNotEmpty && ema21.isNotEmpty
      ? '9: ${ema9.last.toStringAsFixed(1)} | 21: ${ema21.last.toStringAsFixed(1)}'
      : '--',
),
          const Indicator(
            title: 'Bollinger Bands',
            detail: 'Volatilite analizi',
          ),
        ],
      ),
    );
  }

  Widget liquidation() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LİKİDASYON AKIŞI',
            style: TextStyle(
              color: gold,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Info(
                  label: 'LONG LİKİDASYON',
                  value: 'Bekleniyor',
                  color: green,
                ),
              ),
              Expanded(
                child: Info(
                  label: 'SHORT LİKİDASYON',
                  value: 'Bekleniyor',
                  color: red,
                ),
              ),
            ],
          ),
          SizedBox(height: 14),
          Text(
            'Canlı likidasyon verisi henüz bağlı değil.',
            style: TextStyle(color: muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class CandlePainter extends CustomPainter {
  final List<Candle> candles;
  final List<double> ema9;
  final List<double> ema21;

  CandlePainter({
  required this.candles,
  required this.ema9,
  required this.ema21,
});

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    const topPadding = 8.0;
    const bottomPadding = 8.0;

    final values = candles.expand(
      (candle) => [candle.high, candle.low],
    );

    double minPrice = values.reduce((a, b) => a < b ? a : b);
    double maxPrice = values.reduce((a, b) => a > b ? a : b);

    double range = maxPrice - minPrice;

    if (range == 0) range = 1;

    minPrice -= range * 0.05;
    maxPrice += range * 0.05;
    range = maxPrice - minPrice;

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 1;

    for (int i = 0; i < 5; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        gridPaint,
      );
    }

    double yPosition(double value) {
      final usableHeight = size.height - topPadding - bottomPadding;
      return topPadding +
          (maxPrice - value) / range * usableHeight;
    }

    final candleWidth = size.width / candles.length;
    final bodyWidth = (candleWidth * 0.65).clamp(2.0, 12.0);
    // EMA 9 çizgisi
final ema9Paint = Paint()
  ..color = Colors.cyanAccent
  ..strokeWidth = 2
  ..style = PaintingStyle.stroke;

final ema9Path = Path();

for (int i = 0; i < ema9.length && i < candles.length; i++) {
  final x = candleWidth * (i + 0.5);
  final y = yPosition(ema9[i]);

  if (i == 0) {
    ema9Path.moveTo(x, y);
  } else {
    ema9Path.lineTo(x, y);
  }
}

if (ema9.length > 1) {
  canvas.drawPath(ema9Path, ema9Paint);
}

// EMA 21 çizgisi
final ema21Paint = Paint()
  ..color = Colors.orangeAccent
  ..strokeWidth = 2
  ..style = PaintingStyle.stroke;

final ema21Path = Path();

for (int i = 0; i < ema21.length && i < candles.length; i++) {
  final x = candleWidth * (i + 0.5);
  final y = yPosition(ema21[i]);

  if (i == 0) {
    ema21Path.moveTo(x, y);
  } else {
    ema21Path.lineTo(x, y);
  }
}

if (ema21.length > 1) {
  canvas.drawPath(ema21Path, ema21Paint);
}
    for (int i = 0; i < candles.length; i++) {
      final candle = candles[i];

      final rising = candle.close >= candle.open;
      final candleColor = rising ? green : red;

      final centerX = candleWidth * (i + 0.5);

      final highY = yPosition(candle.high);
      final lowY = yPosition(candle.low);
      final openY = yPosition(candle.open);
      final closeY = yPosition(candle.close);

      final wickPaint = Paint()
        ..color = candleColor
        ..strokeWidth = 1.3;

      canvas.drawLine(
        Offset(centerX, highY),
        Offset(centerX, lowY),
        wickPaint,
      );

      final bodyTop = openY < closeY ? openY : closeY;
      final bodyBottom = openY > closeY ? openY : closeY;

      final bodyHeight = (bodyBottom - bodyTop).clamp(1.5, 10000.0);

      final bodyPaint = Paint()
        ..color = candleColor
        ..style = PaintingStyle.fill;

      final rect = Rect.fromCenter(
        center: Offset(centerX, (bodyTop + bodyBottom) / 2),
        width: bodyWidth,
        height: bodyHeight,
      );

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          const Radius.circular(1),
        ),
        bodyPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CandlePainter oldDelegate) {
    return oldDelegate.candles != candles;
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
        Text(
          label,
          style: const TextStyle(color: muted, fontSize: 8),
        ),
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

  const DirectionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.35),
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
            style: const TextStyle(
              color: muted,
              fontSize: 10,
            ),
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

  const Indicator({
    super.key,
    required this.title,
    required this.detail,
    this.value = '--',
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
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  detail,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: gold,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
