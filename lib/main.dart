import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

final notif = FlutterLocalNotificationsPlugin();

class Candle {
  double o, h, l, c;
  int t;
  Candle(this.t, this.o, this.h, this.l, this.c);
}

class Sig {
  bool long;
  double entry, sl, tp1, tp2;
  int idx;
  Sig(this.long, this.entry, this.sl, this.tp1, this.tp2, this.idx);
}

class Liq {
  double price, usd;
  bool longLiq;
  Liq(this.price, this.usd, this.longLiq);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: Home()));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Candle> cs = [];
  List<Sig> sigs = [];
  List<Liq> liqs = [];
  Sig? last;
  WebSocketChannel? kch, lch;
  String durum = 'Baslatiliyor...';

  @override
  void initState() {
    super.initState();
    initNotif();
    start();
  }

  Future<void> initNotif() async {
    try {
      await notif.initialize(const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await notif
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (e) {
      durum = 'Bildirim hatasi: $e';
    }
  }

  Future<void> start() async {
    try {
      if (mounted) setState(() => durum = 'Veri cekiliyor...');
      final r = await http
          .get(Uri.parse(
              'https://fapi.binance.com/fapi/v1/klines?symbol=BTCUSDT&interval=5m&limit=200'))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) {
        throw 'HTTP ${r.statusCode}';
      }
      final List d = jsonDecode(r.body);
      cs = d
          .map((e) => Candle(e[0], double.parse(e[1]), double.parse(e[2]),
              double.parse(e[3]), double.parse(e[4])))
          .toList();
      analyze(false);
      if (mounted) setState(() => durum = 'Canli');
      kch?.sink.close();
      lch?.sink.close();
      kch = WebSocketChannel.connect(
          Uri.parse('wss://fstream.binance.com/ws/btcusdt@kline_5m'));
      kch!.stream.listen((m) {
        final k = jsonDecode(m)['k'];
        final c = Candle(k['t'], double.parse(k['o']), double.parse(k['h']),
            double.parse(k['l']), double.parse(k['c']));
        if (cs.last.t == c.t) {
          cs[cs.length - 1] = c;
        } else {
          cs.add(c);
          if (cs.length > 300) cs.removeAt(0);
        }
        if (k['x'] == true) analyze(true);
        if (mounted) setState(() => durum = 'Canli: ${c.c.toStringAsFixed(1)}');
      }, onDone: reconnect, onError: (_) => reconnect());
      lch = WebSocketChannel.connect(
          Uri.parse('wss://fstream.binance.com/ws/btcusdt@forceOrder'));
      lch!.stream.listen((m) {
        final o = jsonDecode(m)['o'];
        final p = double.parse(o['ap'] == '0' ? o['p'] : o['ap']);
        final q = double.parse(o['q']);
        liqs.insert(0, Liq(p, p * q, o['S'] == 'SELL'));
        if (liqs.length > 40) liqs.removeLast();
        if (mounted) setState(() {});
      }, onError: (_) {});
    } catch (e) {
      if (mounted) setState(() => durum = 'Hata: $e');
      reconnect();
    }
  }

  void reconnect() {
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) start();
    });
  }

  List<double> ema(List<double> v, int n) {
    final k = 2 / (n + 1);
    final o = <double>[v[0]];
    for (var i = 1; i < v.length; i++) {
      o.add(v[i] * k + o[i - 1] * (1 - k));
    }
    return o;
  }

  double rsi(List<double> v, int n) {
    double g = 0, l = 0;
    for (var i = v.length - n; i < v.length; i++) {
      final d = v[i] - v[i - 1];
      if (d > 0) {
        g += d;
      } else {
        l -= d;
      }
    }
    if (l == 0) return 100;
    return 100 - 100 / (1 + g / l);
  }

  double atr(int n) {
    double s = 0;
    for (var i = cs.length - n; i < cs.length; i++) {
      final pc = cs[i - 1].c;
      final tr = [cs[i].h - cs[i].l, (cs[i].h - pc).abs(), (cs[i].l - pc).abs()]
          .reduce((a, b) => a > b ? a : b);
      s += tr;
    }
    return s / n;
  }

  void analyze(bool notify) {
    final cl = cs.map((e) => e.c).toList();
    final a = ema(cl, 9), b = ema(cl, 21);
    final n = cl.length - 1;
    final r = rsi(cl, 14);
    final x = atr(14);
    final up = a[n - 1] <= b[n - 1] && a[n] > b[n] && r > 50 && r < 70;
    final dn = a[n - 1] >= b[n - 1] && a[n] < b[n] && r < 50 && r > 30;
    if (!up && !dn) return;
    final e = cl[n];
    final s = up
        ? Sig(true, e, e - 1.5 * x, e + 2.25 * x, e + 4.5 * x, n)
        : Sig(false, e, e + 1.5 * x, e - 2.25 * x, e - 4.5 * x, n);
    last = s;
    sigs.add(s);
    if (notify) {
      final t = s.long ? 'LONG sinyali' : 'SHORT sinyali';
      final body =
          'Giris ${s.entry.toStringAsFixed(0)}  SL ${s.sl.toStringAsFixed(0)}\nTP1 ${s.tp1.toStringAsFixed(0)}  Hedef ${s.tp2.toStringAsFixed(0)}';
      notif.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          t,
          body,
          const NotificationDetails(
              android: AndroidNotificationDetails('sinyal', 'Sinyaller',
                  importance: Importance.max,
                  priority: Priority.high,
                  styleInformation: BigTextStyleInformation(''))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text('BTCUSDT 5dk'), backgroundColor: Colors.grey[900]),
      body: cs.isEmpty
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(durum,
                      style: const TextStyle(color: Colors.white, fontSize: 16))))
          : Column(children: [
              Container(
                  color: Colors.grey[900],
                  padding: const EdgeInsets.all(4),
                  width: double.infinity,
                  child: Text(durum, style: const TextStyle(color: Colors.white70))),
              Expanded(
                  child: CustomPaint(
                      size: Size.infinite, painter: Chart(cs, sigs, liqs, last))),
              if (last != null)
                Container(
                    color: Colors.grey[900],
                    padding: const EdgeInsets.all(8),
                    width: double.infinity,
                    child: Text(
                        '${last!.long ? 'LONG' : 'SHORT'}  Giris ${last!.entry.toStringAsFixed(0)}  SL ${last!.sl.toStringAsFixed(0)}  TP1 ${last!.tp1.toStringAsFixed(0)}  Hedef ${last!.tp2.toStringAsFixed(0)}',
                        style: TextStyle(
                            color: last!.long ? Colors.green : Colors.red))),
            ]),
    );
  }
}

class Chart extends CustomPainter {
  final List<Candle> cs;
  final List<Sig> sigs;
  final List<Liq> liqs;
  final Sig? last;
  Chart(this.cs, this.sigs, this.liqs, this.last);

  @override
  void paint(Canvas cv, Size sz) {
    final v = cs.length > 80 ? cs.sublist(cs.length - 80) : cs;
    final off = cs.length - v.length;
    double hi = v.map((e) => e.h).reduce((a, b) => a > b ? a : b);
    double lo = v.map((e) => e.l).reduce((a, b) => a < b ? a : b);
    if (last != null) {
      for (final p in [last!.sl, last!.tp1, last!.tp2]) {
        if (p > hi) hi = p;
        if (p < lo) lo = p;
      }
    }
    final pad = (hi - lo) * 0.05;
    hi += pad;
    lo -= pad;
    double y(double p) => sz.height * (hi - p) / (hi - lo);
    final w = sz.width / v.length;
    for (var i = 0; i < v.length; i++) {
      final c = v[i];
      final col = c.c >= c.o ? Colors.green : Colors.red;
      final p = Paint()..color = col..strokeWidth = 1;
      final x = i * w + w / 2;
      cv.drawLine(Offset(x, y(c.h)), Offset(x, y(c.l)), p);
      cv.drawRect(Rect.fromLTRB(i * w + 1, y(c.o > c.c ? c.o : c.c), (i + 1) * w - 1, y(c.o > c.c ? c.c : c.o) + 1), p);
    }
    for (final l in liqs) {
      if (l.price < lo || l.price > hi) continue;
      final p = Paint()
        ..color = (l.longLiq ? Colors.orange : Colors.cyan).withOpacity(0.6)
        ..strokeWidth = (l.usd / 50000).clamp(1.0, 6.0);
      cv.drawLine(Offset(0, y(l.price)), Offset(sz.width, y(l.price)), p);
    }
    for (final s in sigs) {
      final i = s.idx - off;
      if (i < 0 || i >= v.length) continue;
      final tp = TextPainter(
          text: TextSpan(
              text: s.long ? 'L' : 'S',
              style: TextStyle(color: s.long ? Colors.greenAccent : Colors.redAccent, fontSize: 16, fontWeight: FontWeight.bold)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(cv, Offset(i * w, y(s.entry) + (s.long ? 8 : -24)));
    }
    if (last != null) {
      void line(double p, Color c, String t) {
        cv.drawLine(Offset(0, y(p)), Offset(sz.width, y(p)), Paint()..color = c..strokeWidth = 1.5);
        final tp = TextPainter(text: TextSpan(text: '$t ${p.toStringAsFixed(0)}', style: TextStyle(color: c, fontSize: 11)), textDirection: TextDirection.ltr)..layout();
        tp.paint(cv, Offset(4, y(p) - 14));
      }
      line(last!.entry, Colors.white, 'Giris');
      line(last!.sl, Colors.redAccent, 'SL');
      line(last!.tp1, Colors.lightGreen, 'TP1');
      line(last!.tp2, Colors.green, 'Hedef');
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}
