
import 'package:flutter/material.dart';

void main() {
  runApp(const BtcSignalApp());
}

const Color bg = Color(0xFF080B12);
const Color panel = Color(0xFF111722);
const Color gold = Color(0xFFF0B90B);
const Color green = Color(0xFF00C087);
const Color red = Color(0xFFF6465D);
const Color muted = Color(0xFF8993A4);

class BtcSignalApp extends StatelessWidget {
  const BtcSignalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BTC Sinyal V3',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: gold,
          secondary: green,
        ),
        useMaterial3: true,
      ),
      home: const DashboardScreen(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String selectedTime = '15m';
  int selectedTab = 0;

  final List<String> timeframes = [
    '1m', '5m', '15m', '1h', '4h', '1d'
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _header()),
            SliverToBoxAdapter(child: _marketCard()),
            SliverToBoxAdapter(child: _timeframes()),
            SliverToBoxAdapter(child: _chartCard()),
            SliverToBoxAdapter(child: _directionCard()),
            SliverToBoxAdapter(child: _indicatorSection()),
            SliverToBoxAdapter(child: _liquidationCard()),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      ),
      bottomNavigationBar: _bottomNavigation(),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: gold.withOpacity(0.13),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: gold.withOpacity(0.4)),
            ),
            child: const Icon(
              Icons.candlestick_chart,
              color: gold,
              size: 27,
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
                  style: TextStyle(
                    fontSize: 9,
                    color: muted,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white12),
            ),
            child: const Row(
              children: [
                Icon(Icons.circle, size: 7, color: gold),
                SizedBox(width: 6),
                Text(
                  'V3 PREMIUM',
                  style: TextStyle(
                    color: gold,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _marketCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A2332), Color(0xFF101722)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: gold.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.currency_bitcoin,
                  color: gold,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BTC / USDT',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    'BINANCE FUTURES',
                    style: TextStyle(color: muted, fontSize: 9),
                  ),
                ],
              ),
              const Spacer(),
              _statusChip(),
            ],
          ),
          const SizedBox(height: 25),
          const Text(
            'ANLIK BTC FİYATI',
            style: TextStyle(
              color: muted,
              fontSize: 10,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            '---.-- USDT',
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Binance bağlantısı bekleniyor',
            style: TextStyle(color: gold, fontSize: 11),
          ),
          const SizedBox(height: 22),
          const Divider(color: Colors.white12),
          const SizedBox(height: 12),
          const Row(
            children: [
              Expanded(
                child: _MarketInfo(
                  label: '24 SAAT DEĞİŞİM',
                  value: '--',
                  color: muted,
                ),
              ),
              Expanded(
                child: _MarketInfo(
                  label: '24S YÜKSEK',
                  value: '---',
                  color: green,
                ),
              ),
              Expanded(
                child: _MarketInfo(
                  label: '24S DÜŞÜK',
                  value: '---',
                  color: red,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: gold.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Text(
        '● BEKLEMEDE',
        style: TextStyle(
          color: gold,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _timeframes() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: timeframes.map((time) {
          final bool active = selectedTime == time;
          return GestureDetector(
            onTap: () {
              setState(() {
                selectedTime = time;
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: active ? gold : panel,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                time,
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

  Widget _chartCard() {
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
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),
              Text(
                selectedTime,
                style: const TextStyle(
                  color: gold,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(
                Icons.show_chart,
                color: gold,
                size: 18,
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 185,
            width: double.infinity,
            child: CustomPaint(
              painter: ChartPainter(),
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Legend(color: green, label: 'Yükseliş'),
              SizedBox(width: 20),
              _Legend(color: red, label: 'Düşüş'),
              SizedBox(width: 20),
              _Legend(color: gold, label: 'EMA'),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Grafik alanı tasarım ön izlemesidir. Canlı mum verisi henüz bağlı değil.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 9),
          ),
        ],
      ),
    );
  }

  Widget _directionCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('PİYASA YÖNÜ', 'TEKNİK GÖSTERGE'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _directionBox(
                  'LONG',
                  'Veri bekleniyor',
                  green,
                  Icons.trending_up,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _directionBox(
                  'SHORT',
                  'Veri bekleniyor',
                  red,
                  Icons.trending_down,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _directionBox(
    String title,
    String subtitle,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withOpacity(0.3)),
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
              fontSize: 16,
              fontWeight: FontWeight.w900,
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

  Widget _indicatorSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 23, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('TEKNİK ANALİZ', 'GÖSTERGELER'),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white10),
            ),
            child: const Column(
              children: [
                _IndicatorRow(
                  icon: Icons.show_chart,
                  title: 'RSI (14)',
                  description: 'Göreceli güç endeksi',
                ),
                Divider(height: 1, color: Colors.white10),
                _IndicatorRow(
                  icon: Icons.multiline_chart,
                  title: 'MACD',
                  description: 'Trend ve momentum',
                ),
                Divider(height: 1, color: Colors.white10),
                _IndicatorRow(
                  icon: Icons.swap_vert,
                  title: 'EMA 9 / 21',
                  description: 'Üssel hareketli ortalama',
                ),
                Divider(height: 1, color: Colors.white10),
                _IndicatorRow(
                  icon: Icons.waves,
                  title: 'Bollinger Bands',
                  description: 'Volatilite analizi',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _liquidationCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 22, 16, 0),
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
              const Icon(
                Icons.waterfall_chart,
                color: gold,
                size: 21,
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'LİKİDASYON AKIŞI',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Text(
                'BINANCE',
                style: TextStyle(color: muted, fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Row(
            children: [
              Expanded(
                child: _MarketInfo(
                  label: 'LONG LİKİDASYON',
                  value: 'Bekleniyor',
                  color: green,
                ),
              ),
              Expanded(
                child: _MarketInfo(
                  label: 'SHORT LİKİDASYON',
                  value: 'Bekleniyor',
                  color: red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          const Text(
            'Canlı likidasyon verisi henüz bağlanmadı.',
            style: TextStyle(color: muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.7,
          ),
        ),
        const Spacer(),
        Text(
          subtitle,
          style: const TextStyle(
            color: muted,
            fontSize: 9,
            letterSpacing: 0.7,
          ),
        ),
      ],
    );
  }

  Widget _footer() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 22, 16, 25),
      child: Text(
        'BTC SİNYAL V3  •  EĞİTİM VE PİYASA ANALİZİ',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: muted,
          fontSize: 9,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Widget _bottomNavigation() {
    return NavigationBar(
      backgroundColor: const Color(0xFF111722),
      indicatorColor: gold.withOpacity(0.16),
      selectedIndex: selectedTab,
      onDestinationSelected: (index) {
        setState(() {
          selectedTab = index;
        });
        if (index != 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Bu bölüm sonraki geliştirme aşamasında açılacak.'),
            ),
          );
        }
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard, color: gold),
          label: 'Panel',
        ),
        NavigationDestination(
          icon: Icon(Icons.bolt_outlined),
          selectedIcon: Icon(Icons.bolt, color: gold),
          label: 'Sinyaller',
        ),
        NavigationDestination(
          icon: Icon(Icons.waterfall_chart),
          selectedIcon: Icon(Icons.waterfall_chart, color: gold),
          label: 'Likidasyon',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings, color: gold),
          label: 'Ayarlar',
        ),
      ],
    );
  }
}

class _MarketInfo extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MarketInfo({
    required this.label,
    required this.value,
    required this.color,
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
        const SizedBox(height: 7),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _IndicatorRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _IndicatorRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 13,
      ),
      child: Row(
        children: [
          Icon(icon, color: gold, size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
          const Text(
            '--',
            style: TextStyle(
              color: gold,
            
