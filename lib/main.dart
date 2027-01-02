import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:alarm/alarm.dart';
import 'package:file_selector/file_selector.dart';
import 'package:hijri/hijri_calendar.dart';
import 'dart:math' as math;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:just_waveform/just_waveform.dart';
import 'package:path_provider/path_provider.dart';
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:quran/quran.dart' as q;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const version = String.fromEnvironment('VERSION', defaultValue: '1.0.0');
const repo = String.fromEnvironment('REPO');
const green = Color(0xFF0F4D36), gold = Color(0xFFC9A24B), cream = Color(0xFFF9F5EA);
late SharedPreferences p;
final player = AudioPlayer();
final noti = FlutterLocalNotificationsPlugin();
final refresh = ValueNotifier(0);
final nav = GlobalKey<NavigatorState>();
const builtIn = {
  'الحرم المكي 1': 'a1', 'الحرم المكي - محمد رمل': 'a2',
  'مشاري العفاسي - فجر 1': 'a3', 'مشاري العفاسي - فجر 2': 'a4',
  'عبد الباسط عبد الصمد': 'a5', 'محمد رفعت': 'a6',
  'محمد علي البنا': 'a7', 'محمود خليل الحصري': 'a8',
};
Map<String, String> custom = {};
Map<String, String> get sounds => {for (final e in builtIn.entries) e.key: 'assets/azan/${e.value}.mp3', ...custom};
const rnd = 'عشوائي';
String choice(int i) {
  final c = p.getString('snd$i');
  return c == rnd || sounds.containsKey(c) ? c! : sounds.keys.elementAt(i == 0 ? 2 : 0);
}
String soundOf(int i) {
  if (choice(i) != rnd) return sounds[choice(i)]!;
  final list = sounds.keys.where((k) => k.contains('فجر') == (i == 0)).toList()..shuffle();
  return sounds[list.first]!;
}
Map<String, String> customVideos = {};
Map<String, String> get videos => {for (var v = 1; v <= 5; v++) 'مسجد $v': 'assets/video/v$v.mp4', ...customVideos};
String videoChoice(int i) {
  final c = p.getString('vid$i');
  return c == rnd || videos.containsKey(c) ? c! : 'مسجد ${i % 5 + 1}';
}

Future<void> loadCustom() async {
  final dir = await getApplicationDocumentsDirectory();
  customVideos = {
    for (final f in dir.listSync().whereType<File>())
      if (f.uri.pathSegments.last.startsWith('vid_')) f.uri.pathSegments.last.substring(4): f.path
  };
  custom = {
    for (final f in dir.listSync().whereType<File>())
      if (f.uri.pathSegments.last.startsWith('azan_')) f.uri.pathSegments.last.substring(5): f.path
  };
}

const names = ['الفجر', 'الشروق', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
const geo = {
  'مصر': 'القاهرة 30.04,31.24;الجيزة 30.01,31.21;الإسكندرية 31.2,29.92;القليوبية 30.46,31.18;الدقهلية 31.04,31.38;الشرقية 30.59,31.5;الغربية 30.79,31;المنوفية 30.56,31.01;البحيرة 31.04,30.47;كفر الشيخ 31.11,30.94;دمياط 31.42,31.81;بورسعيد 31.27,32.3;الإسماعيلية 30.6,32.27;السويس 29.97,32.55;الفيوم 29.31,30.84;بني سويف 29.07,31.1;المنيا 28.11,30.75;أسيوط 27.18,31.18;سوهاج 26.56,31.7;قنا 26.16,32.72;الأقصر 25.69,32.64;أسوان 24.09,32.9;البحر الأحمر 27.26,33.81;الوادي الجديد 25.45,30.55;مطروح 31.35,27.24;شمال سيناء 31.13,33.8;جنوب سيناء 28.24,33.62',
  'السعودية': 'مكة المكرمة 21.42,39.83;المدينة المنورة 24.47,39.61;الرياض 24.71,46.68;جدة 21.49,39.19;الدمام 26.42,50.09;أبها 18.22,42.5;تبوك 28.38,36.57;بريدة 26.33,43.97;حائل 27.51,41.72;جازان 16.89,42.55;نجران 17.57,44.23',
  'الإمارات': 'أبوظبي 24.45,54.38;دبي 25.2,55.27;الشارقة 25.35,55.42;العين 24.21,55.74;رأس الخيمة 25.8,55.94;الفجيرة 25.13,56.33',
  'الكويت': 'الكويت 29.38,47.98;الجهراء 29.34,47.66;الأحمدي 29.08,48.08',
  'قطر': 'الدوحة 25.29,51.53;الوكرة 25.17,51.6;الخور 25.68,51.5',
  'البحرين': 'المنامة 26.23,50.59;المحرق 26.26,50.61',
  'عُمان': 'مسقط 23.59,58.38;صلالة 17.02,54.09;صحار 24.35,56.73;نزوى 22.93,57.53',
  'اليمن': 'صنعاء 15.37,44.19;عدن 12.79,45.02;تعز 13.58,44.02;الحديدة 14.8,42.95;المكلا 14.54,49.12',
  'العراق': 'بغداد 33.32,44.37;البصرة 30.51,47.78;الموصل 36.34,43.13;أربيل 36.19,44.01;النجف 32,44.34;كركوك 35.47,44.39',
  'سوريا': 'دمشق 33.51,36.28;حلب 36.2,37.13;حمص 34.73,36.72;حماة 35.13,36.75;اللاذقية 35.52,35.79;دير الزور 35.34,40.14',
  'لبنان': 'بيروت 33.89,35.5;طرابلس 34.44,35.84;صيدا 33.56,35.37;زحلة 33.85,35.9',
  'الأردن': 'عمّان 31.95,35.93;إربد 32.56,35.85;الزرقاء 32.07,36.09;العقبة 29.53,35.01',
  'فلسطين': 'القدس 31.77,35.21;غزة 31.5,34.47;رام الله 31.9,35.2;الخليل 31.53,35.1;نابلس 32.22,35.26',
  'السودان': 'الخرطوم 15.5,32.56;بورتسودان 19.62,37.22;الأبيض 13.18,30.22;كسلا 15.45,36.4',
  'ليبيا': 'طرابلس 32.89,13.19;بنغازي 32.12,20.09;مصراتة 32.38,15.09;سبها 27.04,14.43',
  'تونس': 'تونس 36.81,10.18;صفاقس 34.74,10.76;سوسة 35.83,10.64;القيروان 35.68,10.1',
  'الجزائر': 'الجزائر 36.75,3.06;وهران 35.7,-0.63;قسنطينة 36.37,6.61;عنابة 36.9,7.77;ورقلة 31.95,5.32',
  'المغرب': 'الرباط 34.02,-6.84;الدار البيضاء 33.57,-7.59;فاس 34.03,-5;مراكش 31.63,-7.99;طنجة 35.76,-5.83;أكادير 30.43,-9.6',
  'موريتانيا': 'نواكشوط 18.07,-15.96;نواذيبو 20.94,-17.04',
  'الصومال': 'مقديشو 2.05,45.32;هرجيسا 9.56,44.06',
  'جيبوتي': 'جيبوتي 11.57,43.15',
  'جزر القمر': 'موروني -11.72,43.25',
};
Map<String, List<double>> places(String country) => {
  for (final x in geo[country]!.split(';'))
    x.substring(0, x.lastIndexOf(' ')): x.substring(x.lastIndexOf(' ') + 1).split(',').map(double.parse).toList()
};
String get country => p.getString('country') ?? 'مصر';
String get city => places(country).containsKey(p.getString('city')) ? p.getString('city')! : places(country).keys.first;
const methods = {
  'الهيئة المصرية': CalculationMethod.egyptian,
  'أم القرى': CalculationMethod.umm_al_qura,
  'رابطة العالم الإسلامي': CalculationMethod.muslim_world_league,
  'كراتشي': CalculationMethod.karachi,
};

Coordinates get coords {
  final c = places(country)[city]!;
  return (p.getBool('gps') ?? false)
      ? Coordinates(p.getDouble('lat') ?? c[0], p.getDouble('lng') ?? c[1])
      : Coordinates(c[0], c[1]);
}

List<DateTime> times(DateTime day) {
  final m = (methods[p.getString('method')] ?? CalculationMethod.egyptian).getParameters();
  m.madhab = (p.getBool('hanafi') ?? false) ? Madhab.hanafi : Madhab.shafi;
  final t = PrayerTimes(coords, DateComponents.from(day), m);
  final l = [t.fajr, t.sunrise, t.dhuhr, t.asr, t.maghrib, t.isha];
  return [for (var i = 0; i < 6; i++) l[i].add(Duration(minutes: (p.getInt('off$i') ?? 0) + ((p.getBool('dst') ?? false) ? 60 : 0)))];
}

const native = MethodChannel('adhan');
int _awake = 0; // screens that currently need the display on
void keepAwake(bool on) {
  _awake = on ? _awake + 1 : (_awake > 0 ? _awake - 1 : 0);
  native.invokeMethod('awake', _awake > 0);
}

Future<void> askOverlay(BuildContext c) async {
  if (await native.invokeMethod<bool>('allowed') ?? false) {
    if (c.mounted) toast(c, 'الإذن مفعّل بالفعل');
    return;
  }
  if (!c.mounted) return;
  await showDialog(context: c, builder: (d) => AlertDialog(
    title: const Text('ظهور الأذان فوق التطبيقات'),
    content: const Text('ليظهر فيديو الأذان وأنت تستخدم تطبيقاً آخر، فعّل للمؤذن «الظهور فوق التطبيقات الأخرى» من الصفحة التالية.'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(d), child: const Text('لاحقاً')),
      FilledButton(onPressed: () { Navigator.pop(d); native.invokeMethod('ask'); }, child: const Text('فتح الإعدادات')),
    ]));
}

Future<void> schedule() async {
  try {
    final now = DateTime.now();
    await native.invokeMethod('clear');
    for (final x in await Alarm.getAlarms()) {
      if (x.dateTime.isAfter(now)) await Alarm.stop(x.id);
    }
    if (!(p.getBool('notify') ?? true)) return;
    for (var d = 0; d < 5; d++) {
      final t = times(DateTime(now.year, now.month, now.day + d));
      for (var i = 0; i < 6; i++) {
        if (i == 1 || !t[i].isAfter(now)) continue;
        final before = t[i].subtract(const Duration(minutes: 15));
        if ((p.getBool('pre') ?? false) && before.isAfter(now)) {
          await Alarm.set(alarmSettings: AlarmSettings(id: d * 10 + i + 101, dateTime: before, assetAudioPath: 'assets/azan/beep.wav',
            loopAudio: false, androidStopAlarmOnTermination: false, volumeSettings: const VolumeSettings.fixed(),
            notificationSettings: NotificationSettings(title: 'المؤذن', body: 'باقي 15 دقيقة على ${names[i]}', stopButton: 'إيقاف')));
        }
        await native.invokeMethod('at', {'id': d * 10 + i + 1, 'time': t[i].millisecondsSinceEpoch + 1500});
        await Alarm.set(alarmSettings: AlarmSettings(
          id: d * 10 + i + 1, dateTime: t[i], assetAudioPath: soundOf(i),
          loopAudio: false, vibrate: true, androidFullScreenIntent: true,
          androidStopAlarmOnTermination: false,
          volumeSettings: const VolumeSettings.fixed(),
          notificationSettings: NotificationSettings(title: 'المؤذن', body: 'حان الآن وقت صلاة ${names[i]}', stopButton: 'إيقاف'),
        ));
      }
    }
  } catch (e) { debugPrint('$e'); }
}

Future<void> save(String k, Object v) async {
  if (v is bool) await p.setBool(k, v);
  if (v is int) await p.setInt(k, v);
  if (v is double) await p.setDouble(k, v);
  if (v is String) await p.setString(k, v);
  refresh.value++;
  await schedule();
}

Future<void> open(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void toast(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
Future<void> link(String u) => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
Widget icon(String n, [double s = 40]) => Image.asset('assets/I/$n.png', width: s, height: s);
const header = SizedBox.expand(child: Image(image: AssetImage('assets/ui/header.jpg'), fit: BoxFit.cover));
const dark = Color(0xFF0B3D26);
PreferredSizeWidget bar(String title, [List<Widget>? actions]) => AppBar(title: Text(title), actions: actions, flexibleSpace: header,
    shape: const Border(bottom: BorderSide(color: gold, width: 2)));
Widget page(String title, Widget body) => Scaffold(appBar: bar(title), body: body);
Widget panel(Widget child) => Container(margin: const EdgeInsets.all(8), padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(18), border: Border.all(color: gold, width: 1.5)), child: child);
Widget card(Widget child) => Card(color: const Color(0xFFFFFCF3), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: gold)), margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), child: child);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  p = await SharedPreferences.getInstance();
  await Alarm.init();
  await loadAzkar();
  await loadCustom();
  HijriCalendar.setLocal('ar');
  await noti.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  runApp(MaterialApp(
    navigatorKey: nav, debugShowCheckedModeBanner: false, title: 'المؤذن',
    locale: const Locale('ar'), supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: green, primary: green, secondary: gold),
        scaffoldBackgroundColor: cream,
        appBarTheme: const AppBarTheme(backgroundColor: green, foregroundColor: Colors.white, centerTitle: true)),
    home: (p.getBool('seen') ?? false) ? const Shell() : const Welcome(),
  ));
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});
  void enter(BuildContext c) {
    p.setBool('seen', true);
    Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => const Shell()));
  }
  @override
  Widget build(BuildContext c) {
    const yellow = Color(0xFFD4AF37);
    const size = Size.fromHeight(54);
    return Scaffold(backgroundColor: const Color(0xFF0F3D28), body: SafeArea(child: Column(children: [
      Expanded(child: Image.asset('assets/ui/welcome.jpg', width: double.infinity, fit: BoxFit.contain, alignment: Alignment.topCenter)),
      Padding(padding: const EdgeInsets.fromLTRB(28, 12, 28, 20), child: Column(children: [
        FilledButton(style: FilledButton.styleFrom(backgroundColor: yellow, foregroundColor: dark, minimumSize: size), onPressed: () => enter(c),
            child: const Text('البدء', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
        const SizedBox(height: 12),
        OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: yellow, side: const BorderSide(color: yellow), minimumSize: size), onPressed: () => enter(c),
            child: const Text('تصفح كزائر', style: TextStyle(fontSize: 20))),
      ])),
    ])));
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _Shell();
}

class _Shell extends State<Shell> {
  int tab = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  final shown = <int>{};
  Future<void> start() async {
    Alarm.ringing.listen((set) {
      for (final a in set.alarms.where((a) => a.id < 100)) {
        if (!shown.add(a.id)) continue;
        nav.currentState?.push(MaterialPageRoute(builder: (_) => AdhanScreen(a.id, a.notificationSettings.body, a.assetAudioPath ?? '', a.dateTime)))
            .then((_) => shown.remove(a.id));
      }
    });
    final android = noti.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    if (p.getBool('askedFull') != true) {
      await p.setBool('askedFull', true);
      await android?.requestFullScreenIntentPermission();
    }
    await schedule();
    if (p.getBool('gps') == null && mounted) {
      await const Adjust().locate(context);
      if (p.getBool('gps') == null) await p.setBool('gps', false);
    }
    final old = p.getString('version');
    await p.setString('version', version);
    if (old != null && old != version && mounted) {
      await showDialog(context: context, builder: (_) => const AlertDialog(
          title: Text('تم التحديث'), content: Text('أنت الآن على الإصدار $version')));
    }
    if (p.getBool('askedOverlay') != true && mounted) {
      await p.setBool('askedOverlay', true);
      if (mounted) await askOverlay(context);
    }
    if (mounted) checkUpdate(context);
  }

  @override
  Widget build(BuildContext c) => ValueListenableBuilder(valueListenable: refresh, builder: (c, _, __) => Scaffold(
    body: [const Home(), const Adjust(), const QuranList(), const Azkar(), const Sebha(), const Settings()][tab],
    bottomNavigationBar: BottomNavigationBar(currentIndex: tab, type: BottomNavigationBarType.fixed, backgroundColor: dark,
      selectedItemColor: gold, unselectedItemColor: const Color(0xFF9DBBA8), selectedFontSize: 12, unselectedFontSize: 12,
      onTap: (i) => setState(() => tab = i),
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'الرئيسية'),
        BottomNavigationBarItem(icon: Icon(Icons.nightlight_outlined), label: 'الأذان'),
        BottomNavigationBarItem(icon: Icon(Icons.menu_book_outlined), label: 'القرآن'),
        BottomNavigationBarItem(icon: Icon(Icons.campaign_outlined), label: 'الأذكار'),
        BottomNavigationBarItem(icon: Icon(Icons.motion_photos_on_outlined), label: 'السبحة'),
        BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: 'الإعدادات'),
      ]),
  ));
}

Future<void> checkUpdate(BuildContext c, {bool manual = false}) async {
  try {
    final r = await http.get(Uri.parse('https://api.github.com/repos/$repo/releases/latest')).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Exception(r.statusCode);
    final j = jsonDecode(r.body);
    final latest = (j['tag_name'] as String).replaceFirst('v', '');
    if (!c.mounted) return;
    if (int.parse(latest.split('.').last) <= int.parse(version.split('.').last)) {
      if (manual) toast(c, 'أنت على أحدث إصدار');
      return;
    }
    showDialog(context: c, builder: (d) => AlertDialog(
      title: Text('تحديث جديد $latest'), content: Text(j['body'] ?? ''),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('لاحقاً')),
        FilledButton(onPressed: () => link(j['assets'][0]['browser_download_url']), child: const Text('تحديث الآن')),
      ]));
  } catch (_) {
    if (manual && c.mounted) toast(c, 'تعذر التحقق من التحديثات');
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  late final Timer timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  @override
  void dispose() { timer.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext c) {
    timer.isActive;
    final now = DateTime.now(), t = times(now);
    var i = t.indexWhere((x) => x.isAfter(now));
    final next = i < 0 ? times(now.add(const Duration(days: 1)))[0] : t[i];
    if (i < 0) i = 0;
    final left = next.difference(now).toString().split('.').first;
    final features = <(String, String, Widget)>[
      ('f00', 'أوقات الصلاة', const Adjust()),
      ('f01', 'القبلة', const Compass()),
      ('f10', 'القرآن المسموع', const QuranList(audio: true)),
      ('f12', 'خلفيات الأذان', const Backgrounds()),
    ];
    Widget box(Widget child) => Container(margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(14), border: Border.all(color: gold, width: 1.5)), child: child);
    const light = Color(0xFFF1D999);
    return Scaffold(backgroundColor: dark,
      appBar: AppBar(backgroundColor: dark, flexibleSpace: header, title: const Text('المُؤذِن', style: TextStyle(fontSize: 28))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        InkWell(onTap: () => open(c, const Calendar()), child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(16)), child: Column(children: [
          Text(MaterialLocalizations.of(c).formatFullDate(now), style: const TextStyle(color: light, fontSize: 20, fontWeight: FontWeight.bold)),
          Text('${HijriCalendar.fromDate(now).toFormat('dd MMMM yyyy')} هـ', style: const TextStyle(color: Colors.white70)),
        ]))),
        const SizedBox(height: 10),
        AspectRatio(aspectRatio: 549 / 256, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/ui/banner.jpg', fit: BoxFit.fill),
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('الصلاة القادمة: ${names[i]}', style: const TextStyle(color: light, fontSize: 17)),
            Text(left, textDirection: TextDirection.ltr, style: const TextStyle(color: light, fontSize: 40, height: 1.2, fontWeight: FontWeight.bold)),
            const Text('باقي على الأذان', style: TextStyle(color: light, fontSize: 15)),
          ]),
        ]))),
        const SizedBox(height: 10),
        for (var k = 0; k < 6; k++) box(Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7), child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/ui/p$k.png', width: 30, height: 30)),
          const SizedBox(width: 12),
          Text(names[k], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const Spacer(),
          Text(TimeOfDay.fromDateTime(t[k]).format(c), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        ]))),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var k = 0; k < features.length; k++) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(onTap: () => open(c, features[k].$3), child: box(SizedBox(height: 100, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Image.asset('assets/ui/t${3 - k}.png', height: 46),
              Text(features[k].$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
            ])))))),
        ]),
      ]));
  }
}

class Calendar extends StatefulWidget {
  const Calendar({super.key});
  @override
  State<Calendar> createState() => _Calendar();
}

class _Calendar extends State<Calendar> {
  DateTime day = DateTime.now();
  @override
  Widget build(BuildContext c) => page('التقويم الهجري والميلادي', ListView(children: [
    panel(Text('${HijriCalendar.fromDate(day).toFormat('dd MMMM yyyy')} هـ\n${MaterialLocalizations.of(c).formatFullDate(day)}',
        textAlign: TextAlign.center, style: const TextStyle(color: gold, fontSize: 22, height: 1.8))),
    CalendarDatePicker(initialDate: day, firstDate: DateTime(2000), lastDate: DateTime(2060), onDateChanged: (d) => setState(() => day = d)),
  ]));
}

class Adjust extends StatelessWidget {
  const Adjust({super.key});
  Future<void> locate(BuildContext c) async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      final x = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 20));
      await p.setDouble('lat', x.latitude);
      await p.setDouble('lng', x.longitude);
      await save('gps', true);
    } catch (_) {
      if (c.mounted) toast(c, 'تعذر تحديد الموقع، فعّل GPS والإذن');
    }
  }

  Widget drop(String title, String value, Iterable<String> items, Future<void> Function(String) onPick) => card(ListTile(title: Text(title),
      subtitle: DropdownButton<String>(isExpanded: true, value: value, items: [for (final x in items) DropdownMenuItem(value: x, child: Text(x))], onChanged: (v) => onPick(v!))));

  @override
  Widget build(BuildContext c) => ValueListenableBuilder(valueListenable: refresh, builder: (c, _, __) {
    final gps = p.getBool('gps') ?? false;
    final t = times(DateTime.now());
    return page('ضبط أوقات الصلاة', ListView(padding: const EdgeInsets.all(8), children: [
      SegmentedButton<bool>(segments: const [ButtonSegment(value: true, label: Text('تلقائي (GPS)')), ButtonSegment(value: false, label: Text('يدوي'))],
          selected: {gps}, onSelectionChanged: (v) => v.first ? locate(c) : save('gps', false)),
      panel(Text(gps ? 'الموقع: ${p.getDouble('lat')?.toStringAsFixed(2)}، ${p.getDouble('lng')?.toStringAsFixed(2)}' : 'الموقع الحالي: $city، $country',
          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17))),
      if (!gps) ...[
        drop('الدولة', country, geo.keys, (v) async { await p.remove('city'); await save('country', v); }),
        drop('المحافظة / المدينة', city, places(country).keys, (v) => save('city', v)),
      ],
      drop('طريقة الحساب', p.getString('method') ?? 'الهيئة المصرية', methods.keys, (v) => save('method', v)),
      for (var i = 0; i < 6; i++) card(ListTile(title: Text('${names[i]}   ${TimeOfDay.fromDateTime(t[i]).format(c)}'), trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(icon: const Icon(Icons.remove_circle_outline, color: gold), onPressed: () => save('off$i', (p.getInt('off$i') ?? 0) - 1)),
        Text('${p.getInt('off$i') ?? 0} د', textDirection: TextDirection.ltr),
        IconButton(icon: const Icon(Icons.add_circle_outline, color: green), onPressed: () => save('off$i', (p.getInt('off$i') ?? 0) + 1)),
      ]))),
      card(SwitchListTile(title: const Text('التوقيت الصيفي (+ساعة)'), subtitle: const Text('الهاتف يضبطه تلقائياً، فعّله فقط لو المواعيد متأخرة ساعة'),
          value: p.getBool('dst') ?? false, onChanged: (v) => save('dst', v))),
      card(SwitchListTile(title: const Text('العصر على المذهب الحنفي'), value: p.getBool('hanafi') ?? false, onChanged: (v) => save('hanafi', v))),
    ]));
  });
}

class Sounds extends StatefulWidget {
  const Sounds({super.key});
  @override
  State<Sounds> createState() => _Sounds();
}

class _Sounds extends State<Sounds> {
  @override
  void dispose() { player.stop(); super.dispose(); }

  Future<void> add(Future<void> Function(String dir) action) async {
    try {
      await action((await getApplicationDocumentsDirectory()).path);
      await loadCustom();
      if (mounted) setState(() {});
      for (final path in custom.values) {
        await analyze(path);
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذرت إضافة الصوت');
    }
  }

  Future<void> pick() => add((dir) async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'audio', mimeTypes: ['audio/*'])]);
    if (f != null) await f.saveTo('$dir/azan_${f.name}');
  });

  Future<void> download() async {
    final text = TextEditingController();
    final url = await showDialog<String>(context: context, builder: (d) => AlertDialog(
      title: const Text('رابط ملف mp3'), content: TextField(controller: text, textDirection: TextDirection.ltr),
      actions: [TextButton(onPressed: () => Navigator.pop(d, text.text.trim()), child: const Text('تحميل'))]));
    if (url == null || url.isEmpty) return;
    await add((dir) async {
      final r = await http.get(Uri.parse(url));
      if (r.statusCode != 200 || !(r.headers['content-type'] ?? '').contains('audio')) throw Exception('not audio');
      await File('$dir/azan_${DateTime.now().millisecondsSinceEpoch}.mp3').writeAsBytes(r.bodyBytes);
    });
  }

  int prayer = 0;
  @override
  Widget build(BuildContext c) => page('أصوات الأذان', ListView(padding: const EdgeInsets.all(8), children: [
    Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
      for (var i = 0; i < 6; i++)
        if (i != 1) ChoiceChip(label: Text(names[i]), selected: prayer == i, selectedColor: gold, onSelected: (_) => setState(() => prayer = i))]),
    for (final k in [rnd, ...sounds.keys]) card(ListTile(
      leading: k == rnd ? const Icon(Icons.shuffle, color: green) : IconButton(icon: const Icon(Icons.play_circle_fill, color: green, size: 36), onPressed: () {
        final x = sounds[k]!;
        player.play(x.startsWith('assets/') ? AssetSource(x.substring(7)) : DeviceFileSource(x));
      }),
      title: Text(k, style: const TextStyle(fontWeight: FontWeight.bold)),
      trailing: Icon(choice(prayer) == k ? Icons.check_circle : Icons.circle_outlined, color: gold),
      onTap: () async { await save('snd$prayer', k); if (mounted) setState(() {}); })),
    TextButton(onPressed: player.stop, child: const Text('إيقاف المعاينة')),
    card(ListTile(leading: const Icon(Icons.folder_open), title: const Text('إضافة أذان من الهاتف'), onTap: pick)),
    card(ListTile(leading: const Icon(Icons.download), title: const Text('تحميل أذان من رابط'), onTap: download)),
  ]));
}

class QuranList extends StatefulWidget {
  final bool audio;
  const QuranList({super.key, this.audio = false});
  @override
  State<QuranList> createState() => _QuranList();
}

class _QuranList extends State<QuranList> {
  String find = '';
  Widget num(int n) => CircleAvatar(backgroundColor: gold, child: CircleAvatar(radius: 18, backgroundColor: green, foregroundColor: gold, child: Text('$n')));
  @override
  Widget build(BuildContext c) {
    final list = [for (var s = 1; s <= 114; s++) if (q.getSurahNameArabic(s).contains(find)) s];
    return DefaultTabController(length: 2, child: Scaffold(appBar: bar(widget.audio ? 'القرآن المسموع' : 'القرآن الكريم'), body: Column(children: [
      const TabBar(tabs: [Tab(text: 'السور'), Tab(text: 'الأجزاء')]),
      Expanded(child: TabBarView(children: [
        Column(children: [
          Padding(padding: const EdgeInsets.all(8), child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن سورة...', border: OutlineInputBorder()),
              onChanged: (v) => setState(() => find = v.trim()))),
          Expanded(child: ListView(children: [for (final s in list) card(ListTile(leading: num(s),
            title: Text('سورة ${q.getSurahNameArabic(s)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${q.getPlaceOfRevelation(s) == 'Makkah' ? 'مكية' : 'مدنية'} • ${q.getVerseCount(s)} آية • الجزء ${q.getJuzNumber(s, 1)}'),
            trailing: p.getInt('mark') == s ? const Icon(Icons.bookmark, color: gold) : null,
            onTap: () => open(c, widget.audio ? Listen(s) : Reader(s))))])),
        ]),
        ListView(children: [for (var j = 1; j <= 30; j++) card(ListTile(leading: num(j), title: Text('الجزء $j'), onTap: () {
          final f = q.getSurahAndVersesFromJuz(j).entries.first;
          open(c, widget.audio ? Listen(f.key) : Reader(f.key, page: q.getPageNumber(f.key, f.value.first)));
        }))]),
      ])),
    ])));
  }
}

Map<String, String>? _quran;
Future<Map<String, String>> loadQuran() async => _quran ??= {
      for (final v in jsonDecode(await rootBundle.loadString('assets/quran.json'))['verses'])
        v['verse_key'] as String: v['text_uthmani'] as String
    };

const marks = [Color(0x66FFEB3B), Color(0x664CAF50), Color(0x6603A9F4), Color(0x66E91E63)];

// Madani mushaf page images (Quran for Android / quran images project), downloaded once then kept offline
Future<File> pageImage(int n) async {
  final name = 'page${'$n'.padLeft(3, '0')}.png';
  final dir = await Directory('${(await getApplicationDocumentsDirectory()).path}/mushaf').create(recursive: true);
  final file = File('${dir.path}/$name');
  if (await file.exists()) return file;
  final r = await http.get(Uri.parse('https://android.quran.com/data/width_1024/$name')).timeout(const Duration(seconds: 30));
  if (r.statusCode != 200) throw Exception(r.statusCode);
  final part = await File('${file.path}.part').writeAsBytes(r.bodyBytes);
  return part.rename(file.path);
}

final pagesProgress = ValueNotifier<String?>(null);
Future<void> downloadPages() async {
  if (pagesProgress.value?.startsWith('جار') ?? false) return;
  var failed = 0;
  for (var n = 1; n <= 604; n++) {
    pagesProgress.value = 'جار تحميل المصحف: $n / 604';
    try { await pageImage(n); } catch (_) { failed++; }
  }
  pagesProgress.value = failed == 0 ? 'المصحف كامل محفوظ' : 'تعذر تحميل $failed صفحة، أعد المحاولة';
}

class MushafPage extends StatefulWidget {
  final int n;
  const MushafPage(this.n, {super.key});
  @override
  State<MushafPage> createState() => _MushafPage();
}

class _MushafPage extends State<MushafPage> {
  late Future<File> file = pageImage(widget.n);
  @override
  Widget build(BuildContext c) => FutureBuilder(future: file, builder: (c, snap) {
    if (snap.hasError) {
      return Center(child: TextButton(onPressed: () => setState(() { file = pageImage(widget.n); }),
          child: const Text('تعذر تحميل الصفحة، تأكد من الإنترنت واضغط هنا', style: TextStyle(color: Colors.white))));
    }
    if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: gold));
    // black page with white text: invert colors, keep transparency
    return ColorFiltered(colorFilter: const ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]),
        child: Image.file(snap.data!, fit: BoxFit.contain, width: double.infinity, height: double.infinity));
  });
}

class Reader extends StatefulWidget {
  final int s;
  final int? page;
  const Reader(this.s, {super.key, this.page});
  @override
  State<Reader> createState() => _Reader();
}

class _Reader extends State<Reader> {
  late final pages = PageController(initialPage: (widget.page ?? q.getPageNumber(widget.s, 1)) - 1);
  late int surah = widget.s;
  double size = p.getDouble('font') ?? 22;
  @override
  void initState() { super.initState(); keepAwake(true); }
  @override
  void dispose() { keepAwake(false); pages.dispose(); super.dispose(); }
  bool images = p.getBool('images') ?? true;
  bool bars = false;
  late int current = widget.page ?? q.getPageNumber(widget.s, 1);
  void mode(bool v) {
    p.setBool('images', v);
    setState(() => images = v);
  }

  Widget picture(BuildContext c) => Scaffold(backgroundColor: Colors.black,
    appBar: bars ? bar('صفحة $current', [
      IconButton(tooltip: 'حفظ علامة', icon: const Icon(Icons.bookmark_add), onPressed: () { p.setInt('page', current); toast(c, 'تم حفظ علامة الصفحة'); }),
      IconButton(tooltip: 'الذهاب للعلامة', icon: const Icon(Icons.bookmarks), onPressed: () {
        final m = p.getInt('page');
        m == null ? toast(c, 'لا توجد علامة') : pages.jumpToPage(m - 1);
      }),
      IconButton(tooltip: 'تحميل المصحف', icon: const Icon(Icons.download), onPressed: downloadPages),
      IconButton(tooltip: 'نص للتحديد', icon: const Icon(Icons.text_fields), onPressed: () => mode(false)),
    ]) : null,
    body: SafeArea(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => setState(() => bars = !bars),
      child: Column(children: [
        Expanded(child: PageView.builder(controller: pages, itemCount: 604,
            onPageChanged: (i) => setState(() { current = i + 1; surah = q.getPageData(i + 1).first['surah']; }),
            itemBuilder: (c, i) => MushafPage(i + 1))),
        ValueListenableBuilder(valueListenable: pagesProgress, builder: (c, v, _) => v == null || !bars
            ? const SizedBox() : Text(v, style: const TextStyle(color: gold))),
      ]))));

  void menu(int s, int v) => showModalBottomSheet(context: context, builder: (d) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
    const SizedBox(height: 16),
    Text('سورة ${q.getSurahNameArabic(s)} - آية $v'),
    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (final m in marks) IconButton(iconSize: 40, icon: Icon(Icons.circle, color: m.withAlpha(255)),
        onPressed: () async { await p.setInt('h$s:$v', m.toARGB32()); if (d.mounted) Navigator.pop(d); setState(() {}); }),
      IconButton(iconSize: 40, icon: const Icon(Icons.format_color_reset),
        onPressed: () async { await p.remove('h$s:$v'); if (d.mounted) Navigator.pop(d); setState(() {}); }),
    ]),
    ListTile(leading: const Icon(Icons.bookmark_add, color: gold), title: const Text('حفظ علامة على الآية'),
      onTap: () { p.setString('ayah', '$s:$v'); Navigator.pop(d); setState(() {}); }),
  ])));

  Widget pageOf(Map<String, String> text, int n) => SingleChildScrollView(padding: const EdgeInsets.all(8), child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(border: Border.all(color: gold, width: 3), borderRadius: BorderRadius.circular(8)),
    child: Column(children: [
      for (final seg in q.getPageData(n)) ...[
        if (seg['start'] == 1) ...[
          Container(width: double.infinity, margin: const EdgeInsets.symmetric(vertical: 8), padding: const EdgeInsets.all(6), decoration: BoxDecoration(gradient: const LinearGradient(colors: [green, Color(0xFF1C7A52), green]), borderRadius: BorderRadius.circular(10), border: Border.all(color: gold, width: 3)),
            child: Text('سورة ${q.getSurahNameArabic(seg['surah'])}', textAlign: TextAlign.center, style: TextStyle(color: gold, fontSize: size))),
          if (seg['surah'] != 1 && seg['surah'] != 9) Text(q.basmala, style: TextStyle(fontSize: size)),
        ],
        Text.rich(TextSpan(children: [
          for (int v = seg['start']; v <= seg['end']; v++) TextSpan(
            text: '${text['${seg['surah']}:$v']} ${p.getString('ayah') == '${seg['surah']}:$v' ? '🔖' : ''}${q.getVerseEndSymbol(v)} ',
            style: TextStyle(backgroundColor: p.getInt('h${seg['surah']}:$v') == null ? null : Color(p.getInt('h${seg['surah']}:$v')!)),
            recognizer: TapGestureRecognizer()..onTap = () => menu(seg['surah'], v)),
        ]), textAlign: TextAlign.justify, style: TextStyle(fontSize: size, height: 2.1, color: Colors.black)),
      ],
      Text('$n', style: const TextStyle(color: green)),
    ])));

  @override
  Widget build(BuildContext c) => images ? picture(c) : Scaffold(
    appBar: AppBar(flexibleSpace: header, title: Text('سورة ${q.getSurahNameArabic(surah)}'), actions: [
      IconButton(tooltip: 'مصحف', icon: const Icon(Icons.auto_stories), onPressed: () => mode(true)),
      IconButton(icon: const Icon(Icons.bookmarks), onPressed: () {
        final m = p.getString('ayah')?.split(':');
        if (m == null) return toast(c, 'لا توجد علامة');
        pages.jumpToPage(q.getPageNumber(int.parse(m[0]), int.parse(m[1])) - 1);
      }),
      IconButton(icon: const Icon(Icons.headphones), onPressed: () => open(c, Listen(surah))),
      IconButton(icon: const Icon(Icons.bookmark_add), onPressed: () { save('mark', surah); toast(c, 'تم حفظ علامة السورة'); }),
    ]),
    body: FutureBuilder(future: loadQuran(), builder: (c, snap) => snap.hasData
        ? PageView.builder(controller: pages, itemCount: 604,
            onPageChanged: (i) => setState(() => surah = q.getPageData(i + 1).first['surah']),
            itemBuilder: (c, i) => pageOf(snap.data!, i + 1))
        : const Center(child: CircularProgressIndicator())),
    bottomNavigationBar: SafeArea(child: SizedBox(height: 48, child: Slider(min: 18, max: 34, value: size.clamp(18, 34),
        onChanged: (v) { setState(() => size = v); p.setDouble('font', v); }))),
  );
}

const reciters = {
  'مشاري العفاسي': 'https://server8.mp3quran.net/afs/',
  'محمد صديق المنشاوي': 'https://server10.mp3quran.net/minsh/',
  'عبد الباسط': 'https://server7.mp3quran.net/basit/',
  'محمود خليل الحصري': 'https://server13.mp3quran.net/husr/',
  'عبد الرحمن السديس': 'https://server11.mp3quran.net/sds/',
  'سعود الشريم': 'https://server7.mp3quran.net/shur/',
  'ماهر المعيقلي': 'https://server12.mp3quran.net/maher/',
  'سعد الغامدي': 'https://server7.mp3quran.net/s_gmd/',
  'ياسر الدوسري': 'https://server11.mp3quran.net/yasser/',
  'أحمد العجمي': 'https://server10.mp3quran.net/ajm/',
};

final progress = ValueNotifier<String?>(null);
Future<File> surahFile(String reciter, int s) async {
  final key = Uri.parse(reciters[reciter]!).pathSegments.first;
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/quran/$key');
  await dir.create(recursive: true);
  return File('${dir.path}/${'$s'.padLeft(3, '0')}.mp3');
}

Future<void> downloadAll(String reciter) async {
  if (progress.value?.startsWith('جار') ?? false) return;
  var failed = 0;
  for (var s = 1; s <= 114; s++) {
    progress.value = 'جار تحميل $reciter: $s / 114';
    try {
      final f = await surahFile(reciter, s);
      if (await f.exists()) continue;
      final r = await http.Client().send(http.Request('GET', Uri.parse('${reciters[reciter]}${'$s'.padLeft(3, '0')}.mp3')));
      if (r.statusCode != 200) throw Exception(r.statusCode);
      final part = File('${f.path}.part');
      await r.stream.pipe(part.openWrite());
      await part.rename(f.path);
    } catch (_) {
      failed++;
    }
  }
  progress.value = failed == 0 ? 'اكتمل تحميل $reciter' : 'تعذر تحميل $failed سورة، اضغط التحميل مرة أخرى';
}

class Listen extends StatefulWidget {
  final int s;
  const Listen(this.s, {super.key});
  @override
  State<Listen> createState() => _Listen();
}

class _Listen extends State<Listen> {
  late int s = widget.s;
  String reciter = reciters.keys.first;
  @override
  void dispose() { sub.cancel(); player.stop(); super.dispose(); }
  Future<void> play() async {
    try {
      final f = await surahFile(reciter, s);
      await player.play(await f.exists() ? DeviceFileSource(f.path) : UrlSource('${reciters[reciter]}${'$s'.padLeft(3, '0')}.mp3'));
    } catch (_) {
      if (mounted) toast(context, 'تعذر تشغيل الصوت، تأكد من الإنترنت');
    }
  }
  void go(int d) { setState(() => s = (s - 1 + d) % 114 + 1); play(); }
  bool repeat = false;
  late final sub = player.onPlayerComplete.listen((_) => repeat ? play() : go(1));
  @override
  void initState() { super.initState(); sub.resume(); }
  String clock(Duration d) => d.toString().split('.').first;

  @override
  Widget build(BuildContext c) {
    final fav = p.getBool('fav$s') ?? false;
    return page('القرآن المسموع', ListView(padding: const EdgeInsets.all(12), children: [
      card(Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        ClipOval(child: Image.asset('assets/bg/medal.jpg', width: 180)),
        Text('سورة ${q.getSurahNameArabic(s)}', style: const TextStyle(fontSize: 30, color: green, fontWeight: FontWeight.bold)),
        DropdownButton<String>(value: reciter, underline: const SizedBox(), items: [for (final r in reciters.keys) DropdownMenuItem(value: r, child: Text(r))],
            onChanged: (v) { player.stop(); setState(() => reciter = v!); }),
      ]))),
      StreamBuilder(stream: player.onPositionChanged, builder: (c, pos) => FutureBuilder(future: player.getDuration(), builder: (c, dur) {
        final at = pos.data ?? Duration.zero, all = dur.data ?? Duration.zero;
        final max = math.max(all.inSeconds, 1).toDouble();
        return Column(children: [
          Slider(activeColor: gold, max: max, value: at.inSeconds.toDouble().clamp(0, max), onChanged: (v) => player.seek(Duration(seconds: v.toInt()))),
          Row(textDirection: TextDirection.ltr, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(clock(at)), Text(clock(all))]),
        ]);
      })),
      StreamBuilder(stream: player.onPlayerStateChanged, builder: (c, st) {
        final on = st.data == PlayerState.playing;
        Future<void> jump(int sec) async => player.seek((await player.getCurrentPosition() ?? Duration.zero) + Duration(seconds: sec));
        return Row(textDirection: TextDirection.ltr, mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          IconButton(icon: const Icon(Icons.skip_previous, color: green), onPressed: () => go(-1)),
          IconButton(icon: const Icon(Icons.replay_10, color: green), onPressed: () => jump(-10)),
          IconButton(iconSize: 76, color: green, icon: Icon(on ? Icons.pause_circle : Icons.play_circle),
              onPressed: () => on ? player.pause() : st.data == PlayerState.paused ? player.resume() : play()),
          IconButton(icon: const Icon(Icons.forward_10, color: green), onPressed: () => jump(10)),
          IconButton(icon: const Icon(Icons.skip_next, color: green), onPressed: () => go(1)),
        ]);
      }),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(icon: Icon(Icons.repeat, color: repeat ? gold : Colors.grey), onPressed: () => setState(() => repeat = !repeat)),
        IconButton(icon: const Icon(Icons.shuffle), onPressed: () => go(math.Random().nextInt(113) + 1)),
        IconButton(icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: gold), onPressed: () async { await p.setBool('fav$s', !fav); setState(() {}); }),
        IconButton(icon: const Icon(Icons.download), onPressed: () => downloadAll(reciter)),
      ]),
      ValueListenableBuilder(valueListenable: progress, builder: (c, v, _) => Text(v ?? 'زر التحميل ينزّل القرآن كاملاً بصوت الشيخ', textAlign: TextAlign.center)),
      card(ExpansionTile(leading: const Icon(Icons.list), title: const Text('قائمة تشغيل السور'), children: [
        SizedBox(height: 260, child: ListView.builder(itemCount: 114, itemBuilder: (c, i) => ListTile(dense: true, selected: i + 1 == s,
            title: Text('${i + 1}. ${q.getSurahNameArabic(i + 1)}'), onTap: () => go(i + 1 - s))))])),
    ]));
  }
}

ImageProvider bgImage() {
  final b = p.getString('bg') ?? 'assets/bg/b0.jpg';
  return b.startsWith('assets/') ? AssetImage(b) : FileImage(File(b)) as ImageProvider;
}

const styles = ['تلاشي في المنتصف', 'من أعلى لأسفل', 'من أسفل لأعلى', 'من الجانب', 'تكبير', 'كل الأذان مع تمييز الجملة'];
String get style => styles.contains(p.getString('anim')) ? p.getString('anim')! : styles.first;

class Backgrounds extends StatefulWidget {
  const Backgrounds({super.key});
  @override
  State<Backgrounds> createState() => _Backgrounds();
}

class _Backgrounds extends State<Backgrounds> {
  Widget drop(String title, String value, Iterable<String> items, String key) => card(ListTile(title: Text(title),
      subtitle: DropdownButton<String>(isExpanded: true, value: value, items: [for (final k in items) DropdownMenuItem(value: k, child: Text(k))],
          onChanged: (v) async { await p.setString(key, v!); setState(() {}); })));

  Future<void> add() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'video', mimeTypes: ['video/*'])]);
    if (f == null) return;
    await f.saveTo('${(await getApplicationDocumentsDirectory()).path}/vid_${f.name}');
    await loadCustom();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext c) => page('فيديو ونص الأذان', ListView(padding: const EdgeInsets.all(8), children: [
    drop('طريقة ظهور نص الأذان', style, styles, 'anim'),
    for (var i = 0; i < 6; i++)
      if (i != 1) drop('فيديو ${names[i]}', videoChoice(i), [rnd, ...videos.keys], 'vid$i'),
    card(ListTile(leading: const Icon(Icons.video_library), title: const Text('إضافة فيديو من الهاتف'), onTap: add)),
    card(ListTile(leading: const Icon(Icons.timer, color: green), title: const Text('ضبط النص مع صوت المؤذن'), trailing: const Icon(Icons.chevron_right), onTap: () => open(c, const SyncTool()))),
    card(ListTile(title: Text('تقديم النص وقت الأذان: ${(p.getDouble('offset') ?? 0).toStringAsFixed(1)} ثانية'),
        subtitle: Slider(min: -5, max: 5, divisions: 20, value: p.getDouble('offset') ?? 0, onChanged: (v) async { await p.setDouble('offset', v); setState(() {}); }))),
    FilledButton(onPressed: () => open(c, AdhanScreen(0, 'معاينة شاشة الأذان', soundOf(0), DateTime.now())), child: const Text('معاينة')),
  ]));
}

const phrases = [
  'الله أكبر الله أكبر', 'الله أكبر الله أكبر', 'أشهد أن لا إله إلا الله', 'أشهد أن لا إله إلا الله',
  'أشهد أن محمداً رسول الله', 'أشهد أن محمداً رسول الله', 'حي على الصلاة', 'حي على الصلاة',
  'حي على الفلاح', 'حي على الفلاح', 'الله أكبر الله أكبر', 'لا إله إلا الله',
];

class SyncTool extends StatefulWidget {
  const SyncTool({super.key});
  @override
  State<SyncTool> createState() => _SyncTool();
}

class _SyncTool extends State<SyncTool> {
  String sound = sounds.keys.first;
  final marks = <double>[];
  bool running = false;
  List<String> get words => sound.contains('فجر')
      ? [...phrases.take(10), 'الصلاة خير من النوم', 'الصلاة خير من النوم', ...phrases.skip(10)]
      : phrases;
  String get key => 'marks_${sounds[sound]!.split('/').last.replaceAll('.mp3', '')}';

  Future<void> start() async {
    final a = sounds[sound]!;
    marks.clear();
    await player.stop();
    await player.play(a.startsWith('assets/') ? AssetSource(a.substring(7)) : DeviceFileSource(a));
    if (mounted) setState(() => running = true);
  }

  Future<void> mark() async {
    final at = await player.getCurrentPosition();
    if (at == null || !mounted || marks.length >= words.length) return;
    setState(() => marks.add(at.inMilliseconds / 1000));
    if (marks.length == words.length) {
      await p.setStringList(key, [for (final m in marks) '$m']);
      if (mounted) toast(context, 'تم حفظ التوقيت');
    }
  }

  @override
  void dispose() { player.stop(); super.dispose(); }

  @override
  Widget build(BuildContext c) => page('ضبط النص مع الصوت', Padding(padding: const EdgeInsets.all(16), child: Column(children: [
    DropdownButton<String>(isExpanded: true, value: sound, items: [for (final k in sounds.keys) DropdownMenuItem(value: k, child: Text(k))],
        onChanged: (v) { player.stop(); setState(() { sound = v!; running = false; marks.clear(); }); }),
    Text(p.getStringList(key) != null ? 'محفوظ لهذا المؤذن توقيت من ضبطك' : 'شغّل الأذان، واضغط الزر الكبير لحظة بداية كل جملة', textAlign: TextAlign.center),
    Expanded(child: Center(child: Text(marks.length < words.length ? words[marks.length] : '✓', textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 34, color: green, fontWeight: FontWeight.bold)))),
    Text('${marks.length} / ${words.length}'),
    const SizedBox(height: 12),
    FilledButton(style: FilledButton.styleFrom(backgroundColor: gold, minimumSize: const Size.fromHeight(90)),
        onPressed: running && marks.length < words.length ? mark : null, child: const Text('بدأت الجملة الآن', style: TextStyle(fontSize: 22))),
    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      TextButton(onPressed: start, child: const Text('تشغيل من البداية')),
      TextButton(onPressed: marks.isEmpty ? null : () => setState(() => marks.removeLast()), child: const Text('تراجع')),
      TextButton(onPressed: () async { await p.remove(key); setState(() {}); }, child: const Text('التوقيت الأصلي')),
    ]),
  ])));
}

// finds where each phrase starts from the pauses in the recording
List<double>? splitPhrases(List<(double, double)> pauses, double total, int n) {
  final length = total / n;
  var best = <int, (double, List<double>)>{-1: (0, [0.5])};
  for (var k = 1; k < n; k++) {
    final next = <int, (double, List<double>)>{};
    for (final e in best.entries) {
      for (var x = e.key + 1; x < pauses.length; x++) {
        final seg = pauses[x].$1 - e.value.$2.last;
        final cost = e.value.$1 + math.pow((seg - length) / length, 2) - 0.6 * math.min(pauses[x].$2, 1.5);
        if (!next.containsKey(x) || cost < next[x]!.$1) next[x] = (cost, [...e.value.$2, pauses[x].$1]);
      }
    }
    best = next;
  }
  if (best.isEmpty) return null;
  double end((double, List<double>) v) => v.$1 + math.pow((total - v.$2.last - length) / length, 2);
  return best.values.reduce((a, b) => end(a) <= end(b) ? a : b).$2;
}

String markKey(String audio, int count) => 'auto_${audio.split('/').last}_$count';

Future<void> analyze(String audio) async {
  if (p.getStringList(markKey(audio, 12)) != null && p.getStringList(markKey(audio, 14)) != null) return;
  try {
    final dir = await getTemporaryDirectory();
    var file = File(audio);
    if (audio.startsWith('assets/')) {
      final data = await rootBundle.load(audio);
      file = await File('${dir.path}/analyze.mp3').writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    }
    final done = await JustWaveform.extract(audioInFile: file, waveOutFile: File('${dir.path}/analyze.wave'),
        zoom: const WaveformZoom.pixelsPerSecond(100)).firstWhere((x) => x.waveform != null).timeout(const Duration(seconds: 60));
    final w = done.waveform!;
    final loud = [for (var i = 0; i < w.length; i++) (w.getPixelMax(i) - w.getPixelMin(i)).toDouble()];
    final peak = ([...loud]..sort())[(loud.length * .9).floor()];
    final total = w.duration.inMilliseconds / 1000;
    final perSecond = loud.length / total;
    for (final n in [12, 14]) {
      for (final (level, least) in const [(.08, .35), (.12, .25), (.2, .15), (.3, .1)]) {
        final pauses = <(double, double)>[];
        var from = -1;
        for (var i = 0; i < loud.length; i++) {
          if (loud[i] < peak * level) {
            if (from < 0) from = i;
          } else if (from >= 0) {
            final len = (i - from) / perSecond, at = i / perSecond;
            if (len >= least && at > 3 && at < total - 3) pauses.add((at, len));
            from = -1;
          }
        }
        final marks = splitPhrases(pauses, total, n);
        if (marks != null) {
          await p.setStringList(markKey(audio, n), [for (final m in marks) '$m']);
          break;
        }
      }
    }
  } catch (e) { debugPrint('$e'); }
}

const timings = {
  'a1': [0.5, 15.8, 31.1, 47.6, 69.0, 86.3, 106.8, 123.6, 144.7, 161.1, 181.6, 191.2],
  'a2': [0.5, 12.0, 27.7, 50.4, 68.2, 85.4, 104.4, 120.6, 135.7, 152.4, 169.0, 178.7],
  'a3': [0.5, 5.5, 20.3, 34.9, 51.2, 67.1, 80.8, 93.6, 104.9, 116.2, 128.5, 140.6, 157.0, 169.7],
  'a4': [0.5, 20.5, 40.1, 63.5, 81.2, 102.6, 123.3, 142.0, 162.4, 182.1, 198.2, 214.5, 232.7, 266.4],
  'a5': [0.5, 15.2, 30.9, 44.1, 58.7, 73.2, 93.9, 105.8, 135.7, 148.9, 177.5, 193.3],
  'a6': [0.5, 14.1, 30.6, 44.0, 60.2, 76.3, 105.4, 114.5, 142.7, 152.9, 181.2, 193.3],
  'a7': [0.5, 12.4, 26.0, 40.7, 54.3, 54.9, 68.0, 80.1, 97.4, 111.1, 131.9, 143.0],
  'a8': [0.5, 8.6, 15.4, 27.1, 37.7, 50.1, 55.6, 64.5, 73.1, 90.8, 99.9, 114.9],
};

class AdhanScreen extends StatefulWidget {
  final int id;
  final String text, audio;
  final DateTime at;
  const AdhanScreen(this.id, this.text, this.audio, this.at, {super.key});
  @override
  State<AdhanScreen> createState() => _AdhanScreen();
}

class _AdhanScreen extends State<AdhanScreen> {
  VideoPlayerController? video;
  Timer? timer;
  int step = 0;
  bool failed = false;
  int get prayer => widget.id > 0 ? (widget.id - 1) % 10 : 0;
  bool get fajrText => widget.id > 0 ? prayer == 0 : true;
  List<String> get words => fajrText
      ? [...phrases.take(10), 'الصلاة خير من النوم', 'الصلاة خير من النوم', ...phrases.skip(10)]
      : phrases;

  @override
  void initState() {
    super.initState();
    startVideo();
    startWords();
    holdScreen();
  }

  Timer? release;
  bool holding = false;
  void letSleep() {
    if (!holding) return;
    holding = false;
    keepAwake(false);
  }

  // keeps the display on until the adhan recording ends
  Future<void> holdScreen() async {
    holding = true;
    keepAwake(true);
    var length = const Duration(minutes: 6);
    final probe = AudioPlayer();
    try {
      final a = widget.audio;
      await probe.setSource(a.startsWith('assets/') ? AssetSource(a.substring(7)) : DeviceFileSource(a));
      length = await probe.getDuration() ?? length;
    } catch (_) {}
    await probe.dispose();
    if (!mounted) return;
    final left = length - DateTime.now().difference(widget.at) + const Duration(seconds: 3);
    release = Timer(left.isNegative ? Duration.zero : left, letSleep);
  }

  Future<void> startVideo() async {
    var choice = videoChoice(prayer);
    if (choice == rnd) choice = (videos.keys.toList()..shuffle()).first;
    final v = videos[choice]!;
    try {
      final o = VideoPlayerOptions(mixWithOthers: true, allowBackgroundPlayback: true);
      final x = video = v.startsWith('assets/')
          ? VideoPlayerController.asset(v, videoPlayerOptions: o)
          : VideoPlayerController.file(File(v), videoPlayerOptions: o);
      await x.initialize();
      await x.setVolume(0);
      await x.setLooping(true);
      await x.play();
    } catch (e) {
      debugPrint('$e');
      failed = true;
    }
    if (mounted) setState(() {});
  }

  Future<void> startWords() async {
    final name = widget.audio.split('/').last.replaceAll('.mp3', '');
    final saved = p.getStringList('marks_$name');
    List<double>? marks = saved != null ? saved.map(double.parse).toList() : widget.audio.startsWith('assets/') ? timings[name] : null;
    if (marks == null || marks.length != words.length) {
      await analyze(widget.audio);
      marks = p.getStringList(markKey(widget.audio, words.length))?.map(double.parse).toList();
    }
    if (marks == null) {
      var total = 180.0;
      final probe = AudioPlayer();
      try {
        final a = widget.audio;
        await probe.setSource(a.startsWith('assets/') ? AssetSource(a.substring(7)) : DeviceFileSource(a));
        total = (await probe.getDuration())?.inSeconds.toDouble() ?? total;
      } catch (_) {}
      await probe.dispose();
      marks = [for (var i = 0; i < words.length; i++) total * i / words.length];
    }
    if (!mounted) return;
    final times = marks;
    timer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      final sec = DateTime.now().difference(widget.at).inMilliseconds / 1000 + (p.getDouble('offset') ?? 0);
      final n = math.max(0, times.lastIndexWhere((m) => m <= sec));
      if (n != step) setState(() => step = n);
    });
  }

  @override
  void dispose() { release?.cancel(); letSleep(); timer?.cancel(); video?.dispose(); super.dispose(); }

  Widget caption() {
    const shadow = [Shadow(blurRadius: 12), Shadow(blurRadius: 4)];
    TextStyle big(double size, Color color) => TextStyle(color: color, fontSize: size, fontWeight: FontWeight.bold, shadows: shadow);
    if (style == styles.last) {
      return FittedBox(child: Column(children: [
        for (var i = 0; i < words.length; i++) Text(words[i], style: big(i == step ? 30 : 20, i == step ? gold : Colors.white70))]));
    }
    final from = {styles[1]: const Offset(0, -3), styles[2]: const Offset(0, 3), styles[3]: const Offset(1.2, 0)}[style];
    return AnimatedSwitcher(duration: const Duration(milliseconds: 700),
      transitionBuilder: (child, a) => FadeTransition(opacity: a, child: from != null
          ? SlideTransition(position: Tween(begin: from, end: Offset.zero).animate(a), child: child)
          : style == styles[4] ? ScaleTransition(scale: a, child: child) : child),
      child: Text(words[step], key: ValueKey(step), textAlign: TextAlign.center, style: big(40, gold)));
  }

  @override
  Widget build(BuildContext c) => Scaffold(backgroundColor: Colors.black, body: Stack(fit: StackFit.expand, children: [
    if (video?.value.isInitialized ?? false)
      FittedBox(fit: BoxFit.cover, child: SizedBox(width: video!.value.size.width, height: video!.value.size.height, child: VideoPlayer(video!))),
    SafeArea(child: Column(children: [
      const SizedBox(height: 32),
      Text(widget.text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 24, shadows: [Shadow(blurRadius: 12)])),
      if (failed) const Text('تعذر تشغيل الفيديو', style: TextStyle(color: Colors.redAccent)),
      Expanded(child: Center(child: caption())),
      FilledButton(onPressed: () { if (widget.id > 0) Alarm.stop(widget.id); Navigator.pop(c); }, child: const Text('إيقاف وإغلاق')),
      const SizedBox(height: 24),
    ])),
  ]));
}

class Compass extends StatelessWidget {
  const Compass({super.key});
  @override
  Widget build(BuildContext c) {
    final qibla = Qibla(coords).direction;
    return page('بوصلة القبلة', StreamBuilder(stream: magnetometerEventStream(), builder: (c, m) {
      if (!m.hasData) return const Center(child: Text('ضع الهاتف مستوياً (يلزم حساس مغناطيسي)'));
      final heading = math.atan2(-m.data!.x, m.data!.y) * 180 / math.pi;
      final diff = (qibla - heading + 540) % 360 - 180;
      final ok = diff.abs() < 5;
      return Container(color: const Color(0xFF0F3D28), width: double.infinity, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Padding(padding: const EdgeInsets.all(16), child: Transform.rotate(angle: diff * math.pi / 180, child: Image.asset('assets/ui/compass.png'))),
        const SizedBox(height: 24),
        Text(ok ? 'أنت باتجاه القبلة' : 'أدر الهاتف حتى يشير السهم لأعلى', style: TextStyle(color: ok ? Colors.greenAccent : Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('ضع الهاتف مستوياً بعيداً عن المعادن', style: TextStyle(color: gold, fontSize: 16)),
      ]));
    }));
  }
}

const azkar = {
  'أذكار الصباح': [('أصبحنا وأصبح الملك لله، والحمد لله', 1), ('سبحان الله وبحمده', 100), ('أعوذ بكلمات الله التامات من شر ما خلق', 3)],
  'أذكار المساء': [('أمسينا وأمسى الملك لله، والحمد لله', 1), ('بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم', 3), ('أعوذ بكلمات الله التامات من شر ما خلق', 3)],
  'أذكار بعد الصلاة': [('أستغفر الله', 3), ('سبحان الله', 33), ('الحمد لله', 33), ('الله أكبر', 33)],
  'أذكار النوم والاستيقاظ': [('باسمك اللهم أموت وأحيا', 1), ('الحمد لله الذي أحيانا بعد ما أماتنا وإليه النشور', 1)],
};

Map<String, List<(String, int)>> allAzkar = azkar;
Future<void> loadAzkar() async {
  try {
    final data = jsonDecode(await rootBundle.loadString('assets/adhkar.json')) as List;
    if (data.isEmpty) return;
    allAzkar = {for (final x in data) x['category'] as String: [for (final z in x['array']) (z['text'] as String, int.tryParse('${z['count']}') ?? 1)]};
  } catch (e) { debugPrint('$e'); }
}


class Azkar extends StatefulWidget {
  const Azkar({super.key});
  @override
  State<Azkar> createState() => _Azkar();
}

class _Azkar extends State<Azkar> {
  String find = '';
  String today(String t) => 'z$t${DateTime.now().toString().substring(0, 10)}';
  IconData look(String t) => t.contains('صباح') ? Icons.wb_sunny : t.contains('مساء') ? Icons.nightlight : t.contains('النوم') ? Icons.bed
      : t.contains('الصلاة') || t.contains('المسجد') ? Icons.mosque : t.contains('السفر') ? Icons.explore : Icons.menu_book;

  @override
  Widget build(BuildContext c) {
    final list = allAzkar.entries.where((e) => e.key.contains(find)).toList();
    final all = allAzkar.entries.take(4);
    final total = all.fold(0, (a, e) => a + e.value.length);
    final done = all.fold(0, (a, e) => a + math.min(p.getInt(today(e.key)) ?? 0, e.value.length));
    return page('الأذكار والأدعية', Column(children: [
      Padding(padding: const EdgeInsets.all(10), child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'ابحث عن ذكر أو دعاء...',
          filled: true, fillColor: Colors.white, enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: gold))),
          onChanged: (v) => setState(() => find = v.trim()))),
      panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('حصن المسلم اليومي', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        Text('أتممت $done من $total ذكر', style: const TextStyle(color: gold)),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: total == 0 ? 0 : done / total, color: gold, backgroundColor: Colors.white24, minHeight: 8),
      ])),
      Expanded(child: GridView.count(crossAxisCount: 2, children: [for (final e in list) InkWell(
        onTap: () async { await open(c, Zikr(e.key, e.value)); if (mounted) setState(() {}); },
        child: card(Padding(padding: const EdgeInsets.all(8), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CircleAvatar(radius: 28, backgroundColor: green, child: Icon(look(e.key), color: gold, size: 30)),
          const SizedBox(height: 8),
          Text(e.key, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('${p.getInt(today(e.key)) ?? 0} / ${e.value.length} ذكر', style: const TextStyle(fontSize: 12)),
        ]))))])),
    ]));
  }
}

class Zikr extends StatefulWidget {
  final String title;
  final List<(String, int)> list;
  const Zikr(this.title, this.list, {super.key});
  @override
  State<Zikr> createState() => _Zikr();
}

class _Zikr extends State<Zikr> {
  late final done = List.filled(widget.list.length, 0);
  @override
  Widget build(BuildContext c) => page(widget.title, ListView(children: [
    for (var i = 0; i < done.length; i++) card(ListTile(
      title: Text(widget.list[i].$1, style: const TextStyle(fontSize: 20, height: 1.8)),
      subtitle: Text('${done[i]} / ${widget.list[i].$2}'),
      onTap: () {
        setState(() { if (done[i] < widget.list[i].$2) done[i]++; });
        p.setInt('z${widget.title}${DateTime.now().toString().substring(0, 10)}', [for (var k = 0; k < done.length; k++) if (done[k] >= widget.list[k].$2) k].length);
      }))
  ]));
}

class Sebha extends StatefulWidget {
  const Sebha({super.key});
  @override
  State<Sebha> createState() => _Sebha();
}

class _Sebha extends State<Sebha> {
  int n = 0, total = p.getInt('total') ?? 0;
  bool shake = true;
  String word = 'سبحان الله وبحمده';
  void tap() {
    if (shake) HapticFeedback.mediumImpact();
    setState(() { n++; total++; });
    p.setInt('total', total);
  }
  Widget outline(IconData i, String t, VoidCallback f) => Expanded(child: Padding(padding: const EdgeInsets.all(6), child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: gold, side: const BorderSide(color: gold), minimumSize: const Size.fromHeight(46)),
      onPressed: f, icon: Icon(i), label: Text(t))));

  @override
  Widget build(BuildContext c) => Scaffold(backgroundColor: const Color(0xFF0C3B28), appBar: bar('السبحة الإلكترونية'),
    body: ListView(padding: const EdgeInsets.all(12), children: [
      panel(Row(children: [
        const Icon(Icons.track_changes, color: gold, size: 34),
        const SizedBox(width: 12),
        Expanded(child: Text('مجموع التسبيحات: $total', style: const TextStyle(color: Colors.white, fontSize: 17))),
      ])),
      const SizedBox(height: 16),
      Center(child: SizedBox.square(dimension: 240, child: Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: Beads(n == 0 ? 0 : (n - 1) % 33 + 1)),
        Container(margin: const EdgeInsets.all(24), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: gold, width: 3)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('الدورة: ${n ~/ 100 + 1}', style: const TextStyle(color: Colors.white70)),
            Text('$n', style: const TextStyle(color: gold, fontSize: 58, fontWeight: FontWeight.bold)),
            Text('${n % 100} / 100', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70)),
          ])),
      ]))),
      Text(word, textAlign: TextAlign.center, style: const TextStyle(color: gold, fontSize: 28, height: 2.6)),
      Center(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: green, minimumSize: const Size(250, 66)),
          onPressed: tap, icon: const Icon(Icons.touch_app), label: const Text('اضغط للتسبيح', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)))),
      const SizedBox(height: 12),
      Row(children: [
        outline(Icons.refresh, 'إعادة ضبط', () => setState(() => n = 0)),
        outline(Icons.vibration, shake ? 'الاهتزاز يعمل' : 'الاهتزاز متوقف', () => setState(() => shake = !shake)),
      ]),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (final w in ['سبحان الله وبحمده', 'سبحان الله', 'الحمد لله', 'الله أكبر', 'أستغفر الله', 'لا إله إلا الله'])
          Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: Text(w), selected: word == w, selectedColor: gold, onSelected: (_) => setState(() { word = w; n = 0; })))])),
    ]));
}

class Beads extends CustomPainter {
  final int n;
  Beads(this.n);
  @override
  void paint(Canvas canvas, Size s) {
    final mid = s.center(Offset.zero);
    for (var i = 0; i < 33; i++) {
      final a = i * 2 * math.pi / 33 - math.pi / 2;
      canvas.drawCircle(mid + Offset(math.cos(a), math.sin(a)) * (s.width / 2), 7, Paint()..color = i < n ? gold : Colors.white24);
    }
  }
  @override
  bool shouldRepaint(Beads old) => old.n != n;
}

class Settings extends StatelessWidget {
  const Settings({super.key});
  Widget row(IconData i, String title, String sub, VoidCallback tap) =>
      ListTile(leading: Icon(i, color: green), title: Text(title), subtitle: Text(sub), trailing: const Icon(Icons.chevron_right), onTap: tap);
  Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold)));
  @override
  Widget build(BuildContext c) => page('الإعدادات', ListView(children: [
    head('إعدادات الصلاة والأذان'),
    card(Column(children: [
      row(Icons.access_time, 'طريقة حساب المواقيت', p.getString('method') ?? 'الهيئة المصرية', () => open(c, const Adjust())),
      row(Icons.volume_up, 'صوت الأذان والتنبيهات', 'مؤذن لكل صلاة', () => open(c, const Sounds())),
      row(Icons.video_library, 'فيديو ونص الأذان', 'لكل فرض', () => open(c, const Backgrounds())),
      row(Icons.location_on_outlined, 'الموقع', (p.getBool('gps') ?? false) ? 'تلقائي (GPS)' : '$city، $country', () => open(c, const Adjust())),
      row(Icons.explore_outlined, 'القبلة', 'البوصلة', () => open(c, const Compass())),
      row(Icons.calendar_month, 'التقويم', 'هجري وميلادي', () => open(c, const Calendar())),
      row(Icons.layers, 'ظهور الأذان فوق التطبيقات', 'إذن مطلوب لظهور الفيديو', () => askOverlay(c)),
      SwitchListTile(title: const Text('تنبيهات الأذان'), value: p.getBool('notify') ?? true, onChanged: (v) => save('notify', v)),
      SwitchListTile(title: const Text('التذكير قبل الأذان'), subtitle: const Text('15 دقيقة قبل الصلاة'), value: p.getBool('pre') ?? false, onChanged: (v) => save('pre', v)),
    ])),
    head('الدعم والمساعدة'),
    card(Column(children: [
      row(Icons.chat, 'الدعم عبر واتساب', '01156595034', () => link('https://wa.me/201156595034')),
      row(Icons.download, 'التحقق من التحديثات', 'الإصدار $version', () => checkUpdate(c, manual: true)),
    ])),
    const Padding(padding: EdgeInsets.all(16), child: Text('التطبيق مجاني للجميع', textAlign: TextAlign.center)),
  ]));
}
