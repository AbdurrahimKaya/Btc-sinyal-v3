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
    loadMarketData();
    loadCandles();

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
          const Row(
            children: [
              Expanded(
                child: DirectionCard(
                  title: 'LONG',
                  subtitle: 'Analiz bekleniyor',
                  color: green,
                  icon: Icons.trending_up,
                ),
              ),
              SizedBox(width: 10),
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
        children: const [
          Text(
            'TEKNİK ANALİZ',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          SizedBox(height: 12),
          Indicator(title: 'RSI (14)', detail: 'Göreceli güç endeksi'),
          Indicator(title: 'MACD', detail: 'Trend ve momentum'),
          Indicator(title: 'EMA 9 / 21', detail: 'Üssel hareketli ortalama'),
          Indicator(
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
        border: Border.all(color: color.withValues(alpha: 0.35)),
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

  const Indicator({
    super.key,
    required this.title,
    required this.detail,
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
          const Text(
            '--',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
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
