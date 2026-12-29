import 'package:flutter/material.dart';
import 'package:adhan/adhan.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'adhkar.dart';

final notif = FlutterLocalNotificationsPlugin();
const green = Color(0xFF0F766E);
const names = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  await notif.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: green, scaffoldBackgroundColor: const Color(0xFFF2FAF8)),
    builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
    home: const Home(),
  ));
}

List<DateTime> timesFor(Coordinates c, DateTime day) {
  final p = CalculationMethod.other.getParameters()
    ..fajrAngle = 19
    ..ishaAngle = 17;
  p.adjustments.dhuhr = 5;
  p.adjustments.maghrib = 3;
  final t = PrayerTimes(c, DateComponents.from(day), p);
  return [t.fajr, t.dhuhr, t.asr, t.maghrib, t.isha];
}

Future<void> schedule(Coordinates c) async {
  final android = notif.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
  await android?.requestExactAlarmsPermission();
  await notif.cancelAll();
  const details = NotificationDetails(
      android: AndroidNotificationDetails('adhan_v1', 'الأذان',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          visibility: NotificationVisibility.public,
          sound: RawResourceAndroidNotificationSound('adhan')));
  final now = DateTime.now();
  for (var d = 0; d < 7; d++) {
    final times = timesFor(c, DateTime(now.year, now.month, now.day + d));
    for (var i = 0; i < 5; i++) {
      if (times[i].isBefore(now)) continue;
      await notif.zonedSchedule(d * 10 + i, 'حان وقت صلاة ${names[i]}', 'الله أكبر',
          tz.TZDateTime.from(times[i], tz.UTC), details,
          androidScheduleMode: AndroidScheduleMode.alarmClock,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
    }
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Coordinates coords = Coordinates(30.4278, -9.5981); // أكادير
  String status = 'جاري ضبط الأذان…';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final s = await SharedPreferences.getInstance();
    var lat = s.getDouble('lat'), lng = s.getDouble('lng');
    try {
      await Geolocator.requestPermission();
      final pos = await Geolocator.getCurrentPosition(
          timeLimit: const Duration(seconds: 10));
      lat = pos.latitude;
      lng = pos.longitude;
      await s.setDouble('lat', lat);
      await s.setDouble('lng', lng);
    } catch (_) {}
    if (lat != null && lng != null) coords = Coordinates(lat, lng);
    try {
      await schedule(coords);
      status = 'الأذان مضبوط لـ 7 أيام. افتح التطبيق مرة في الأسبوع.';
    } catch (e) {
      status = 'تعذر ضبط الأذان: اسمح بالإشعارات والمنبهات';
    }
    if (mounted) setState(() {});
  }

  String hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final times = timesFor(coords, DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('أذان المسلم'), backgroundColor: green, foregroundColor: Colors.white),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(status, textAlign: TextAlign.center),
        for (var i = 0; i < 5; i++)
          Card(child: ListTile(
              title: Text(names[i], style: const TextStyle(fontSize: 20)),
              trailing: Text(hm(times[i]), style: const TextStyle(fontSize: 20)))),
        const SizedBox(height: 12),
        for (final e in {'أذكار الصباح': morning, 'أذكار المساء': evening}.entries)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilledButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => AdhkarPage(e.key, e.value))),
                  child: Text(e.key))),
      ]),
    );
  }
}

class AdhkarPage extends StatefulWidget {
  final String title;
  final List<(String, int)> items;
  const AdhkarPage(this.title, this.items, {super.key});
  @override
  State<AdhkarPage> createState() => _AdhkarState();
}

class _AdhkarState extends State<AdhkarPage> {
  late final left = [for (final a in widget.items) a.$2];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: left.length,
          itemBuilder: (_, i) => Card(
            color: left[i] == 0 ? const Color(0xFFCCEBE5) : Colors.white,
            child: InkWell(
              onTap: () => setState(() { if (left[i] > 0) left[i]--; }),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text(widget.items[i].$1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, height: 1.9)),
                  const SizedBox(height: 8),
                  Text(left[i] == 0 ? 'تم ✓' : 'المتبقي: ${left[i]}'),
                ]),
              ),
            ),
          ),
        ),
      );
}
