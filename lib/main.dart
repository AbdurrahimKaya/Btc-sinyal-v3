import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const BtcSignalApp());

const bg = Color(0xFF080B12);
const panel = Color(0xFF111722);
const gold = Color(0xFFF0B90B);
const green = Color(0xFF00C087);
const red = Color(0xFFF6465D);
const muted = Color(0xFF8993A4);

const baseUrl = 'https://fapi.binance.com';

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

class OrderLevel {
  final double price;
  final double quantity;

  const OrderLevel({
    required this.price,
    required this.quantity,
  });

  factory OrderLevel.fromJson(List<dynamic> json) {
    return OrderLevel(
      price: double.parse(json[0].toString()),
      quantity: double.parse(json[1].toString()),
    );
  }

  double get total => price * quantity;
}

class FuturesData {
  final double openInterest;
  final double markPrice;
  final double indexPrice;
  final double fundingRate;
  final int nextFundingTime;

  const FuturesData({
    required this.openInterest,
    required this.markPrice,
    required this.indexPrice,
    required this.fundingRate,
    required this.nextFundingTime,
  });
}
class LiquidationEvent {
  final String side;
  final double price;
  final double quantity;
  final double total;
  final DateTime time;

  const LiquidationEvent({
    required this.side,
    required this.price,
    required this.quantity,
    required this.total,
    required this.time,
  });

  bool get isLongLiquidation => side == 'SELL';

  factory LiquidationEvent.fromJson(Map<String, dynamic> json) {
    final order = json['o'] as Map<String, dynamic>;

    final quantity = double.parse(order['q'].toString());
    final averagePrice = double.tryParse(
          order['ap']?.toString() ?? '',
        ) ??
        0;

    final orderPrice = double.tryParse(
          order['p']?.toString() ?? '',
        ) ??
        0;

    final price = averagePrice > 0 ? averagePrice : orderPrice;

    return LiquidationEvent(
      side: order['S'].toString(),
      price: price,
      quantity: quantity,
      total: price * quantity,
      time: DateTime.fromMillisecondsSinceEpoch(
        int.parse(json['E'].toString()),
      ),
      
    );
  }
}
List<double> calculateEMA(List<Candle> candles, int period) {
  if (candles.isEmpty) return [];

  final multiplier = 2 / (period + 1);
  final result = <double>[];

  double previous = candles.first.close;
  result.add(previous);

  for (int i = 1; i < candles.length; i++) {
    previous =
        (candles[i].close - previous) * multiplier + previous;
    result.add(previous);
  }

  return result;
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

  final averageGain = gains / period;
  final averageLoss = losses / period;

  if (averageLoss == 0) {
    return averageGain == 0 ? 50 : 100;
  }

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
    previous =
        (values[i] - previous) * multiplier + previous;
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
  WebSocket? liquidationSocket;
StreamSubscription<dynamic>? liquidationSubscription;
Timer? liquidationReconnectTimer;

List<LiquidationEvent> liquidationEvents = [];

bool liquidationConnected = false;
bool liquidationConnecting = false;
  String timeframe = '15m';

  final List<String> timeframes = [
    '1m', '5m', '15m', '1h', '4h', '1d', '1M',
  ];

  List<Candle> candles = [];
  List<double> ema9 = [];
  List<double> ema21 = [];

  double rsi = 0;

  MacdData macdData = const MacdData(
    macd: 0,
    signal: 0,
    histogram: 0,
  );

  double? price;
  double? change;
  double? high;
  double? low;

  FuturesData? futuresData;

  List<OrderLevel> bids = [];
  List<OrderLevel> asks = [];

  bool loading = true;
  bool connected = false;
  bool candlesLoading = false;
  bool futuresLoading = false;
  bool orderBookLoading = false;

  String error = '';
  String candleError = '';
  String futuresError = '';
  String orderBookError = '';

  Timer? refreshTimer;
  Timer? candleTimer;
  Timer? futuresTimer;
  Timer? orderBookTimer;

  bool marketRequestInProgress = false;
  bool futuresRequestInProgress = false;
  bool orderBookRequestInProgress = false;

  int candleRequestId = 0;
  int selectedTab = 0;

  @override
  void initState() {
    super.initState();
    connectLiquidationStream();
    loadMarketData();
    loadCandles();
    loadFuturesData();
    loadOrderBook();
    

    refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => loadMarketData(),
    );

    candleTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => loadCandles(),
    );

    futuresTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => loadFuturesData(),
    );

    orderBookTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => loadOrderBook(),
    );
  }
Future<void> connectLiquidationStream() async {
  if (liquidationConnecting || liquidationConnected) return;

  liquidationConnecting = true;

  try {
    final socket = await WebSocket.connect(
      'wss://fstream.binance.com/ws/btcusdt@forceOrder',
    ).timeout(const Duration(seconds: 15));

    if (!mounted) {
      await socket.close();
      return;
    }

    liquidationSocket = socket;
    liquidationConnecting = false;

    setState(() {
      liquidationConnected = true;
    });

    liquidationSubscription = socket.listen(
      (message) {
        try {
          final data = jsonDecode(message.toString())
              as Map<String, dynamic>;

          if (data['e'] != 'forceOrder') return;

          final event = LiquidationEvent.fromJson(data);

          if (!mounted) return;

          setState(() {
            liquidationEvents.insert(0, event);

            if (liquidationEvents.length > 30) {
              liquidationEvents.removeLast();
            }
          });
        } catch (_) {
          // Hatalı veya beklenmeyen mesajı atla.
        }
      },
      onDone: () {
        _handleLiquidationDisconnect();
      },
      onError: (_) {
        _handleLiquidationDisconnect();
      },
      cancelOnError: true,
    );
  } catch (_) {
    liquidationConnecting = false;
    _handleLiquidationDisconnect();
  }
}

void _handleLiquidationDisconnect() {
  liquidationConnected = false;
  liquidationConnecting = false;

  if (mounted) {
    setState(() {});
  }

  liquidationReconnectTimer?.cancel();

  if (!mounted) return;

  liquidationReconnectTimer = Timer(
    const Duration(seconds: 5),
    connectLiquidationStream,
  );
}
  @override
  void dispose() {
    liquidationReconnectTimer?.cancel();
    liquidationSubscription?.cancel();
    liquidationSocket?.close();
    refreshTimer?.cancel();
    candleTimer?.cancel();
    futuresTimer?.cancel();
    orderBookTimer?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> getJson(String path) async {
    final uri = Uri.parse('$baseUrl$path');

    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw Exception('Sunucu yanıtı: ${response.statusCode}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<void> loadMarketData() async {
    if (marketRequestInProgress) return;

    marketRequestInProgress = true;

    try {
      final data = await getJson(
        '/fapi/v1/ticker/24hr?symbol=BTCUSDT',
      );

      if (!mounted) return;

      setState(() {
        price = double.parse(data['lastPrice'].toString());
        change =
            double.parse(data['priceChangePercent'].toString());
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
        error = 'Piyasa verisi alınamadı';
      });
    } finally {
      marketRequestInProgress = false;
    }
  }

  Future<void> loadCandles() async {
    final requestId = ++candleRequestId;
    final selectedTimeframe = timeframe;

    if (mounted) {
      setState(() {
        candlesLoading = true;
        candleError = '';
      });
    }

    try {
      final uri = Uri.parse(
        '$baseUrl/fapi/v1/klines'
        '?symbol=BTCUSDT&interval=$selectedTimeframe&limit=100',
      );

      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('Mum verisi alınamadı');
      }

      final data = jsonDecode(response.body) as List<dynamic>;

      final loadedCandles = data
          .map((item) => Candle.fromJson(item as List<dynamic>))
          .toList();

      if (!mounted || requestId != candleRequestId) return;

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
      if (!mounted || requestId != candleRequestId) return;

      setState(() {
        candlesLoading = false;
        candleError = 'Mum verileri yüklenemedi';
      });
    }
  }

  Future<void> loadFuturesData() async {
    if (futuresRequestInProgress) return;

    futuresRequestInProgress = true;

    if (mounted) {
      setState(() => futuresLoading = true);
    }

    try {
      final results = await Future.wait([
        getJson('/fapi/v1/openInterest?symbol=BTCUSDT'),
        getJson('/fapi/v1/premiumIndex?symbol=BTCUSDT'),
      ]);

      final interest = results[0];
      final premium = results[1];

      final loaded = FuturesData(
        openInterest:
            double.parse(interest['openInterest'].toString()),
        markPrice:
            double.parse(premium['markPrice'].toString()),
        indexPrice:
            double.parse(premium['indexPrice'].toString()),
        fundingRate:
            double.parse(premium['lastFundingRate'].toString()),
        nextFundingTime:
            int.parse(premium['nextFundingTime'].toString()),
      );

      if (!mounted) return;

      setState(() {
        futuresData = loaded;
        futuresLoading = false;
        futuresError = '';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        futuresLoading = false;
        futuresError = 'Vadeli piyasa verileri alınamadı';
      });
    } finally {
      futuresRequestInProgress = false;
    }
  }

  Future<void> loadOrderBook() async {
    if (orderBookRequestInProgress) return;

    orderBookRequestInProgress = true;

    if (mounted) {
      setState(() => orderBookLoading = true);
    }

    try {
      final data = await getJson(
        '/fapi/v1/depth?symbol=BTCUSDT&limit=20',
      );

      final loadedBids = (data['bids'] as List<dynamic>)
          .map((item) => OrderLevel.fromJson(item as List<dynamic>))
          .toList();

      final loadedAsks = (data['asks'] as List<dynamic>)
          .map((item) => OrderLevel.fromJson(item as List<dynamic>))
          .toList();

      if (!mounted) return;

      setState(() {
        bids = loadedBids;
        asks = loadedAsks;
        orderBookLoading = false;
        orderBookError = '';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        orderBookLoading = false;
        orderBookError = 'Emir defteri alınamadı';
      });
    } finally {
      orderBookRequestInProgress = false;
    }
  }

  String money(double? value) {
    if (value == null) return '--';

    return value.toStringAsFixed(2);
  }

  String compact(double value) {
    if (value >= 1000000000) {
      return '${(value / 1000000000).toStringAsFixed(2)} B';
    }

    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(2)} M';
    }

    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(2)} K';
    }

    return value.toStringAsFixed(2);
  }

  String fundingCountdown() {
    final data = futuresData;
    if (data == null) return '--';

    final remaining = data.nextFundingTime -
        DateTime.now().millisecondsSinceEpoch;

    if (remaining <= 0) return 'Yaklaşıyor';

    final hours = remaining ~/ 3600000;
    final minutes = (remaining % 3600000) ~/ 60000;

    return '${hours}s ${minutes}dk';
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      panelPage(),
      signalsPage(),
      liquidationPage(),
      settingsPage(),
    ];

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: gold,
          backgroundColor: panel,
          onRefresh: () async {
            await Future.wait([
              loadMarketData(),
              loadCandles(),
              loadFuturesData(),
              loadOrderBook(),
            ]);
          },
          child: IndexedStack(
            index: selectedTab,
            children: pages,
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: panel,
        indicatorColor: gold.withValues(alpha: 0.15),
        selectedIndex: selectedTab,
        onDestinationSelected: (value) {
          setState(() {
            selectedTab = value;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Panel',
          ),
          NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            selectedIcon: Icon(Icons.bolt),
            label: 'Sinyaller',
          ),
          NavigationDestination(
            icon: Icon(Icons.waterfall_chart_outlined),
            selectedIcon: Icon(Icons.waterfall_chart),
            label: 'Likidasyon',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ayarlar',
          ),
        ],
      ),
    );
  }

  Widget panelPage() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        header(),
        market(),
        timeButtons(),
        chart(),
        futuresPanel(),
        orderBookPanel(),
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'BTC SİNYAL • EĞİTİM VE PİYASA ANALİZİ',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 9),
          ),
        ),
      ],
    );
  }

  Widget signalsPage() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        header(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Text(
            'TEKNİK GÖSTERGE MERKEZİ',
            style: TextStyle(
              color: gold,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        timeButtons(),
        direction(),
        indicators(),
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Text(
            'Bu ekran teknik göstergelerin mevcut değerlerini '
            'eğitim amacıyla gösterir. Göstergeler tek başına '
            'gelecekteki fiyat hareketini kesin olarak belirlemez.',
            style: TextStyle(
              color: muted,
              fontSize: 10,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget liquidationPage() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        header(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Text(
            'LİKİDASYON MERKEZİ',
            style: TextStyle(
              color: gold,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        liquidationPanel(),
        liquidationHeatmapPanel(),
      ],
    );
  }

  Widget settingsPage() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        header(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'UYGULAMA AYARLARI',
            style: TextStyle(
              color: gold,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'BAĞLANTI DURUMU',
                style: TextStyle(
                  color: gold,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 18),
              settingsRow(
                'Binance piyasa verisi',
                connected ? 'Bağlı' : 'Bağlantı yok',
                connected ? green : red,
              ),
              settingsRow(
                'Likidasyon WebSocket',
                liquidationConnected ? 'Bağlı' : 'Bağlantı yok',
                liquidationConnected ? green : red,
              ),
              settingsRow(
                'Grafik zaman dilimi',
                timeframe,
                gold,
              ),
              settingsRow(
                'Piyasa yenileme',
                '5 saniye',
                muted,
              ),
              settingsRow(
                'Grafik yenileme',
                '15 saniye',
                muted,
              ),
              const Divider(color: Colors.white12, height: 28),
              const Text(
                'VERİ KAYNAĞI',
                style: TextStyle(
                  color: gold,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Binance Futures herkese açık piyasa verileri '
                'kullanılmaktadır.',
                style: TextStyle(
                  color: muted,
                  fontSize: 10,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: gold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () async {
                    await Future.wait([
                      loadMarketData(),
                      loadCandles(),
                      loadFuturesData(),
                      loadOrderBook(),
                    ]);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('TÜM VERİLERİ YENİLE'),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'BTC SİNYAL\nEğitim ve piyasa analiz uygulaması',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: muted,
              fontSize: 10,
              height: 1.6,
            ),
          ),
        ),
      ],
    );
  }

  Widget settingsRow(String title, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: muted,
                fontSize: 11,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
Widget header() {
  return Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        const Icon(
          Icons.currency_bitcoin,
          color: Colors.orange,
          size: 32,
        ),
        const SizedBox(width: 10),
        const Text(
          'BTC SİNYAL',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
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
      padding: const EdgeInsets.all(12),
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
          const SizedBox(height: 10),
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
                    fontSize: 22,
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
          const SizedBox(height: 10),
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
            height: 340,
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
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.circle, color: green, size: 8),
              SizedBox(width: 5),
              Text(
                'Yükseliş',
                style: TextStyle(color: muted, fontSize: 9),
              ),
              SizedBox(width: 18),
              Icon(Icons.circle, color: red, size: 8),
              SizedBox(width: 5),
              Text(
                'Düşüş',
                style: TextStyle(color: muted, fontSize: 9),
              ),
              Spacer(),
              Text(
                'EMA 9 / 21',
                style: TextStyle(color: muted, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${candles.length} mum',
            style: const TextStyle(color: muted, fontSize: 9),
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
            'PİYASA GÖSTERGELERİ',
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
                ? '9: ${ema9.last.toStringAsFixed(1)} | '
                    '21: ${ema21.last.toStringAsFixed(1)}'
                : '--',
          ),
          const Indicator(
            title: 'Bollinger Bands',
            detail: 'Bir sonraki aşamada eklenecek',
          ),
        ],
      ),
    );
  }

  Widget futuresPanel() {
    final data = futuresData;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'VADELİ PİYASA VERİLERİ',
                  style: TextStyle(
                    color: gold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (futuresLoading)
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: gold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Info(
                  label: 'OPEN INTEREST',
                  value: data == null
                      ? '--'
                      : compact(data.openInterest),
                  color: gold,
                ),
              ),
              Expanded(
                child: Info(
                  label: 'FUNDING RATE',
                  value: data == null
                      ? '--'
                      : '${(data.fundingRate * 100).toStringAsFixed(4)}%',
                  color: data == null
                      ? muted
                      : data.fundingRate >= 0
                          ? green
                          : red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Info(
                  label: 'MARK PRICE',
                  value: data == null
                      ? '--'
                      : money(data.markPrice),
                  color: green,
                ),
              ),
              Expanded(
                child: Info(
                  label: 'INDEX PRICE',
                  value: data == null
                      ? '--'
                      : money(data.indexPrice),
                  color: gold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Info(
            label: 'SONRAKİ FONLAMA',
            value: fundingCountdown(),
            color: muted,
          ),
          if (futuresError.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              futuresError,
              style: const TextStyle(color: red, fontSize: 10),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'Open Interest, sözleşme adedi cinsindendir; tek başına long veya short yönünü göstermez.',
            style: TextStyle(color: muted, fontSize: 9),
          ),
        ],
      ),
    );
  }

  Widget orderBookPanel() {
    final bidTotal =
        bids.fold<double>(0, (sum, item) => sum + item.total);
    final askTotal =
        asks.fold<double>(0, (sum, item) => sum + item.total);

    final total = bidTotal + askTotal;

    final bidPercent = total == 0 ? 0.5 : bidTotal / total;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'EMİR DEFTERİ',
                  style: TextStyle(
                    color: gold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (orderBookLoading)
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: gold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'İlk 20 alış ve satış fiyat seviyesi',
            style: TextStyle(color: muted, fontSize: 9),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Info(
                  label: 'ALIŞ EMİRLERİ',
                  value: '${compact(bidTotal)} USDT',
                  color: green,
                ),
              ),
              Expanded(
                child: Info(
                  label: 'SATIŞ EMİRLERİ',
                  value: '${compact(askTotal)} USDT',
                  color: red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 9,
              child: Row(
                children: [
                  Expanded(
                    flex: (bidPercent * 1000).round().clamp(1, 999),
                    child: Container(color: green),
                  ),
                  Expanded(
                    flex: ((1 - bidPercent) * 1000)
                        .round()
                        .clamp(1, 999),
                    child: Container(color: red),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              Expanded(
                child: Text(
                  'ALIŞ FİYATI',
                  style: TextStyle(color: green, fontSize: 10),
                ),
              ),
              Text(
                'MİKTAR (BTC)',
                style: TextStyle(color: muted, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (bids.isEmpty)
            const Text(
              'Alış verisi bekleniyor',
              style: TextStyle(color: muted, fontSize: 10),
            )
          else
            ...bids.take(8).map(
              (item) => OrderRow(
                price: item.price,
                quantity: item.quantity,
                color: green,
              ),
            ),
          const Divider(color: Colors.white12, height: 24),
          const Row(
            children: [
              Expanded(
                child: Text(
                  'SATIŞ FİYATI',
                  style: TextStyle(color: red, fontSize: 10),
                ),
              ),
              Text(
                'MİKTAR (BTC)',
                style: TextStyle(color: muted, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (asks.isEmpty)
            const Text(
              'Satış verisi bekleniyor',
              style: TextStyle(color: muted, fontSize: 10),
            )
          else
            ...asks.take(8).map(
              (item) => OrderRow(
                price: item.price,
                quantity: item.quantity,
                color: red,
              ),
            ),
          if (orderBookError.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              orderBookError,
              style: const TextStyle(color: red, fontSize: 10),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'Emir defteri anlık bekleyen limit emirlerini gösterir. Emirler değişebilir veya iptal edilebilir; bu veri gerçekleşmiş likidasyon anlamına gelmez.',
            style: TextStyle(color: muted, fontSize: 9),
          ),
        ],
      ),
    );
  }
  Widget liquidationHeatmapPanel() {
    const leverages = [5, 10, 20, 25, 50,100];
    final currentPrice = price;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.local_fire_department, color: gold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'TAHMİNİ LİKİDASYON ISI HARİTASI',
                  style: TextStyle(
                    color: gold,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Kaldıraç senaryolarına göre varsayımsal fiyat hareketleri.',
            style: TextStyle(color: muted, fontSize: 9),
          ),
          const SizedBox(height: 16),
          if (currentPrice == null || currentPrice <= 0)
            const Text(
              'BTC fiyatı bekleniyor...',
              style: TextStyle(color: muted, fontSize: 11),
            )
          else ...[
            Info(
              label: 'REFERANS BTC FİYATI',
              value: '${money(currentPrice)} USDT',
              color: gold,
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    'KALDIRAÇ',
                    style: TextStyle(color: muted, fontSize: 9),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'AŞAĞI SENARYO',
                    style: TextStyle(color: red, fontSize: 9),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'YUKARI SENARYO',
                    style: TextStyle(color: green, fontSize: 9),
                  ),
                ),
              ],
            ),
            const Divider(color: Colors.white12, height: 20),
            ...leverages.map((leverage) {
              final movement = 1 / leverage;
              final downPrice = currentPrice * (1 - movement);
              final upPrice = currentPrice * (1 + movement);
              final percent = (movement * 100).toStringAsFixed(2);


Widget liquidationHeatmapPanel() {
  final currentPrice = price ?? 0.0;

  if (liquidationEvents.isEmpty) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LİKİDASYON DAĞILIMI',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          const Icon(Icons.bar_chart, color: Colors.white38, size: 36),
          const SizedBox(height: 10),
          Text(
            'Henüz canlı tasfiye olayı alınmadı.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 8),
          Text(
            'Veriler geldikçe fiyat seviyelerine göre dağılım burada gösterilecek.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  final events = List<LiquidationEvent>.from(liquidationEvents)
    ..sort((a, b) => a.price.compareTo(b.price));

  final minEventPrice = events.first.price;
  final maxEventPrice = events.last.price;

  final range = maxEventPrice - minEventPrice;
  final binSize = range == 0 ? 1.0 : range / 8;

  final bins = List.generate(9, (index) {
    final lower = minEventPrice + binSize * index;
    final upper = index == 8
        ? double.infinity
        : minEventPrice + binSize * (index + 1);

    final matching = events.where((event) {
      return event.price >= lower && event.price < upper;
    }).toList();

    final longTotal = matching
        .where((event) => event.isLongLiquidation)
        .fold<double>(0, (sum, event) => sum + event.total);

    final shortTotal = matching
        .where((event) => !event.isLongLiquidation)
        .fold<double>(0, (sum, event) => sum + event.total);

    return {
      'price': lower,
      'long': longTotal,
      'short': shortTotal,
      'count': matching.length,
    };
  }).where((bin) => (bin['count'] as int) > 0).toList();

  final maxTotal = bins.fold<double>(0, (maximum, bin) {
    final total = (bin['long'] as double) + (bin['short'] as double);
    return total > maximum ? total : maximum;
  });

  String formatPrice(double value) {
    return value.toStringAsFixed(0);
  }

  String formatAmount(double value) {
    if (value >= 1000000) {
      return '\$${(value / 1000000).toStringAsFixed(2)}M';
    }
    if (value >= 1000) {
      return '\$${(value / 1000).toStringAsFixed(1)}K';
    }
    return '\$${value.toStringAsFixed(0)}';
  }

  return Container(
    margin: const EdgeInsets.all(16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.waterfall_chart, color: Colors.orange),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'LİKİDASYON DAĞILIMI',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'CANLI AKIŞ',
                style: TextStyle(
                  color: Colors.green,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Binance akışından alınan son tasfiye olaylarının fiyat dağılımı',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Gözlenen fiyat aralığı',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            Text(
              '\$${formatPrice(minEventPrice)} - \$${formatPrice(maxEventPrice)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (currentPrice > 0)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: gold.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: gold.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.currency_bitcoin, color: gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'GÜNCEL BTC FİYATI',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '\$${formatPrice(currentPrice)}',
                  style: TextStyle(
                    color: gold,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),

        const SizedBox(height: 18),

        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: const BoxDecoration(
                color: Colors.redAccent,
                shape: BoxShape.circle,

  Widget liquidationHeatmapPanel() {
    final currentPrice = price ?? 0.0;

    final events = liquidationEvents
        .where((event) => event.price > 0)
        .toList()
      ..sort((a, b) => a.price.compareTo(b.price));

    String formatPrice(double value) =>
        value.toStringAsFixed(0);

    String formatAmount(double value) {
      if (value >= 1000000) {
        return '\$${(value / 1000000).toStringAsFixed(2)}M';
      }
      if (value >= 1000) {
        return '\$${(value / 1000).toStringAsFixed(1)}K';
      }
      return '\$${value.toStringAsFixed(0)}';
    }

    final bins = <Map<String, dynamic>>[];

    if (events.isNotEmpty) {
      final minPrice = events.first.price;
      final maxPrice = events.last.price;
      final range = maxPrice - minPrice;
      final binSize = range > 0 ? range / 8 : 1.0;

      for (int i = 0; i < 9; i++) {
        final lower = minPrice + binSize * i;
        final upper = i == 8
            ? double.infinity
            : minPrice + binSize * (i + 1);

        final matching = events.where((event) =>
            event.price >= lower && event.price < upper);

        final longTotal = matching
            .where((event) => event.isLongLiquidation)
            .fold<double>(0, (sum, event) => sum + event.total);

        final shortTotal = matching
            .where((event) => !event.isLongLiquidation)
            .fold<double>(0, (sum, event) => sum + event.total);

        final count = matching.length;

        if (count > 0) {
          bins.add({
            'price': lower,
            'long': longTotal,
            'short': shortTotal,
            'count': count,
          });
        }
      }
    }

    final maxTotal = bins.fold<double>(0, (maximum, bin) {
      final total =
          (bin['long'] as double) + (bin['short'] as double);
      return total > maximum ? total : maximum;
    });

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.waterfall_chart, color: gold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'LİKİDASYON DAĞILIMI',
                  style: TextStyle(
                    color: gold,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Binance canlı akışında gözlenen son tasfiye olayları.',
            style: TextStyle(color: muted, fontSize: 10),
          ),
          const SizedBox(height: 16),

          if (currentPrice > 0)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: gold.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: gold.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.currency_bitcoin, color: gold),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'GÜNCEL BTC FİYATI',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '\$${formatPrice(currentPrice)}',
                    style: const TextStyle(
                      color: gold,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 16),

          const Row(
            children: [
              Icon(Icons.circle, color: red, size: 9),
              SizedBox(width: 5),
              Text('Long tasfiyesi', style: TextStyle(fontSize: 10)),
              SizedBox(width: 14),
              Icon(Icons.circle, color: green, size: 9),
              SizedBox(width: 5),
              Text('Short tasfiyesi', style: TextStyle(fontSize: 10)),
            ],
          ),

          const SizedBox(height: 16),

          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.bar_chart,
                      color: muted,
                      size: 35,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Henüz tasfiye olayı alınmadı.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Gözlenen fiyat aralığı',
                  style: TextStyle(color: muted, fontSize: 10),
                ),
                Text(
                  '\$${formatPrice(events.first.price)} - '
                  '\$${formatPrice(events.last.price)}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            ...bins.reversed.map((bin) {
              final longValue = bin['long'] as double;
              final shortValue = bin['short'] as double;
              final total = longValue + shortValue;
              final count = bin['count'] as int;

              final widthFactor = maxTotal > 0
                  ? (total / maxTotal).clamp(0.0, 1.0).toDouble()
                  : 0.0;

              final longFlex = longValue > 0
                  ? (longValue / total * 1000)
                      .round()
                      .clamp(1, 1000)
                      .toInt()
                  : 0;

              final shortFlex = shortValue > 0
                  ? (shortValue / total * 1000)
                      .round()
                      .clamp(1, 1000)
                      .toInt()
                  : 0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '\$${formatPrice(bin['price'] as double)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '$count olay',
                          style: TextStyle(
                            color: muted,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatAmount(total),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: Container(
                        height: 12,
                        width: double.infinity,
                        color: Colors.white10,
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: widthFactor,
                          child: Row(
                            children: [
                              if (longFlex > 0)
                                Expanded(
                                  flex: longFlex,
                                  child: Container(color: red),
                                ),
                              if (shortFlex > 0)
                                Expanded(
                                  flex: shortFlex,
                                  child: Container(color: green),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisAlignment:
                          MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Long: ${formatAmount(longValue)}',
                          style: const TextStyle(
                            color: red,
                            fontSize: 9,
                          ),
                        ),
                        Text(
                          'Short: ${formatAmount(shortValue)}',
                          style: const TextStyle(
                            color: green,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],

          const Divider(color: Colors.white12),
          const SizedBox(height: 8),
          const Text(
            'Bilgi: Bu grafik yalnızca alınan son Binance tasfiye '
            'bildirimlerini gösterir. Tüm piyasanın eksiksiz '
            'likidasyon haritası veya geleceğe yönelik tahmin değildir.',
            style: TextStyle(
              color: muted,
              fontSize: 9,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }


  Widget liquidationPanel() {
  final longEvents = liquidationEvents
      .where((event) => event.isLongLiquidation)
      .toList();

  final shortEvents = liquidationEvents
      .where((event) => !event.isLongLiquidation)
      .toList();

  final longTotal = longEvents.fold<double>(
    0,
    (sum, event) => sum + event.total,
  );

  final shortTotal = shortEvents.fold<double>(
    0,
    (sum, event) => sum + event.total,
  );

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
        Row(
          children: [
            const Expanded(
              child: Text(
                'CANLI LİKİDASYON AKIŞI',
                style: TextStyle(
                  color: gold,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Icon(
              Icons.circle,
              size: 9,
              color: liquidationConnected ? green : red,
            ),
            const SizedBox(width: 6),
            Text(
              liquidationConnected ? 'CANLI' : 'BAĞLANIYOR',
              style: TextStyle(
                color: liquidationConnected ? green : red,
                fontSize: 9,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Info(
                label: 'LONG TASFİYE',
                value: '${compact(longTotal)} USDT',
                color: green,
              ),
            ),
            Expanded(
              child: Info(
                label: 'SHORT TASFİYE',
                value: '${compact(shortTotal)} USDT',
                color: red,
              ),
            ),
          ],
        ),
        const Divider(color: Colors.white12, height: 25),
        if (liquidationEvents.isEmpty)
          const Padding(
            padding: EdgeInsets.all(15),
            child: Center(
              child: Text(
                'Henüz yayınlanan likidasyon olayı yok.',
                style: TextStyle(color: muted, fontSize: 10),
              ),
            ),
          )
        else
          ...liquidationEvents.take(15).map((event) {
            final isLong = event.isLongLiquidation;
            final color = isLong ? green : red;

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      isLong ? 'LONG' : 'SHORT',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 9,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${event.price.toStringAsFixed(2)} USDT',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${event.quantity.toStringAsFixed(4)} BTC',
                          style: const TextStyle(
                            color: muted,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${compact(event.total)} USDT',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 10),
        const Text(
          'Binance tarafından yayınlanan BTCUSDT tasfiye emirleridir. '
          'Tüm piyasanın eksiksiz likidasyon kaydı değildir.',
          style: TextStyle(color: muted, fontSize: 9),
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

    const padding = 8.0;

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

    double yPosition(double value) {
      final usableHeight = size.height - padding * 2;
      return padding +
          (maxPrice - value) / range * usableHeight;
    }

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

    final candleWidth = size.width / candles.length;
    final bodyWidth = (candleWidth * 0.65).clamp(2.0, 12.0);

    void drawEma(List<double> values, Color color) {
      if (values.length < 2) return;

      final paint = Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;

      final path = Path();

      for (int i = 0; i < values.length && i < candles.length; i++) {
        final x = candleWidth * (i + 0.5);
        final y = yPosition(values[i]);

        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      canvas.drawPath(path, paint);
    }

    for (int i = 0; i < candles.length; i++) {
      final candle = candles[i];

      final rising = candle.close >= candle.open;
      final color = rising ? green : red;

      final centerX = candleWidth * (i + 0.5);

      final highY = yPosition(candle.high);
      final lowY = yPosition(candle.low);
      final openY = yPosition(candle.open);
      final closeY = yPosition(candle.close);

      final wickPaint = Paint()
        ..color = color
        ..strokeWidth = 1.3;

      canvas.drawLine(
        Offset(centerX, highY),
        Offset(centerX, lowY),
        wickPaint,
      );

      final bodyTop = openY < closeY ? openY : closeY;
      final bodyBottom = openY > closeY ? openY : closeY;
      final bodyHeight =
          (bodyBottom - bodyTop).clamp(1.5, 10000.0);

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
        Paint()..color = color,
      );
    }

    drawEma(ema9, Colors.cyanAccent);
    drawEma(ema21, Colors.orangeAccent);
  }

  @override
  bool shouldRepaint(covariant CandlePainter oldDelegate) {
    return oldDelegate.candles != candles ||
        oldDelegate.ema9 != ema9 ||
        oldDelegate.ema21 != ema21;
  }
}

class OrderRow extends StatelessWidget {
  final double price;
  final double quantity;
  final Color color;

  const OrderRow({
    super.key,
    required this.price,
    required this.quantity,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              price.toStringAsFixed(2),
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            quantity.toStringAsFixed(4),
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
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: gold,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
