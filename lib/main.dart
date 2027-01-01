import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:alarm/alarm.dart';
import 'package:file_selector/file_selector.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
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
String soundOf(int i) => sounds[p.getString('snd$i')] ?? sounds.values.elementAt(i == 0 ? 2 : 0);

Future<void> loadCustom() async {
  final dir = await getApplicationDocumentsDirectory();
  custom = {
    for (final f in dir.listSync().whereType<File>())
      if (f.uri.pathSegments.last.startsWith('azan_')) f.uri.pathSegments.last.substring(5): f.path
  };
}

const names = ['الفجر', 'الشروق', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
const cities = {
  'القاهرة': [30.0444, 31.2357], 'الإسكندرية': [31.2001, 29.9187],
  'المنصورة': [31.0409, 31.3785], 'أسيوط': [27.1809, 31.1837],
  'أسوان': [24.0889, 32.8998], 'مكة المكرمة': [21.4225, 39.8262],
  'المدينة المنورة': [24.4672, 39.6111], 'الرياض': [24.7136, 46.6753],
};
const methods = {
  'الهيئة المصرية': CalculationMethod.egyptian,
  'أم القرى': CalculationMethod.umm_al_qura,
  'رابطة العالم الإسلامي': CalculationMethod.muslim_world_league,
  'كراتشي': CalculationMethod.karachi,
};

Coordinates get coords {
  final c = cities[p.getString('city') ?? 'القاهرة']!;
  return (p.getBool('gps') ?? false)
      ? Coordinates(p.getDouble('lat') ?? c[0], p.getDouble('lng') ?? c[1])
      : Coordinates(c[0], c[1]);
}

List<DateTime> times(DateTime day) {
  final m = (methods[p.getString('method')] ?? CalculationMethod.egyptian).getParameters();
  m.madhab = (p.getBool('hanafi') ?? false) ? Madhab.hanafi : Madhab.shafi;
  final t = PrayerTimes(coords, DateComponents.from(day), m);
  final l = [t.fajr, t.sunrise, t.dhuhr, t.asr, t.maghrib, t.isha];
  return [for (var i = 0; i < 6; i++) l[i].add(Duration(minutes: p.getInt('off$i') ?? 0))];
}

Future<void> schedule() async {
  try {
    final now = DateTime.now();
    for (final x in await Alarm.getAlarms()) {
      if (x.dateTime.isAfter(now)) await Alarm.stop(x.id);
    }
    if (!(p.getBool('notify') ?? true)) return;
    for (var d = 0; d < 5; d++) {
      final t = times(DateTime(now.year, now.month, now.day + d));
      for (var i = 0; i < 6; i++) {
        if (i == 1 || !t[i].isAfter(now)) continue;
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

void open(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void toast(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
Future<void> link(String u) => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
Widget icon(String n, [double s = 40]) => Image.asset('assets/I/$n.png', width: s, height: s);
Widget page(String title, Widget body) => Scaffold(appBar: AppBar(title: Text(title)), body: body);
Widget card(Widget child) => Card(color: Colors.white, margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), child: child);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  p = await SharedPreferences.getInstance();
  await Alarm.init();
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
  @override
  Widget build(BuildContext c) => Scaffold(backgroundColor: green, body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
    ClipRRect(borderRadius: BorderRadius.circular(32), child: icon('logo', 160)),
    const Text('المؤذن', style: TextStyle(color: gold, fontSize: 44, fontWeight: FontWeight.bold)),
    const Text('رفيقك لصلاتك وعبادتك', style: TextStyle(color: Colors.white, fontSize: 18)),
    const SizedBox(height: 48),
    FilledButton(style: FilledButton.styleFrom(backgroundColor: gold, minimumSize: const Size(260, 50)),
      onPressed: () { p.setBool('seen', true); Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => const Shell())); },
      child: const Text('البدء')),
  ])));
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

  Future<void> start() async {
    final android = noti.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    Alarm.ringing.listen((set) {
      for (final a in set.alarms) {
        showDialog(context: nav.currentContext!, builder: (d) => AlertDialog(
          title: const Text('المؤذن'), content: Text(a.notificationSettings.body),
          actions: [FilledButton(onPressed: () { Alarm.stop(a.id); Navigator.pop(d); }, child: const Text('إيقاف الأذان'))]));
      }
    });
    await schedule();
    final old = p.getString('version');
    await p.setString('version', version);
    if (old != null && old != version && mounted) {
      await showDialog(context: context, builder: (_) => const AlertDialog(
          title: Text('تم التحديث'), content: Text('أنت الآن على الإصدار $version')));
    }
    if (mounted) checkUpdate(context);
  }

  @override
  Widget build(BuildContext c) => ValueListenableBuilder(valueListenable: refresh, builder: (c, _, __) => Scaffold(
    body: [const Home(), const Adjust(), const QuranList(), const Azkar(), const Sebha(), const Settings()][tab],
    bottomNavigationBar: NavigationBar(selectedIndex: tab, backgroundColor: cream,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: [
        for (final e in {'home': 'الرئيسية', 'adhan': 'الأذان', 'quran': 'القرآن', 'azkar': 'الأذكار', 'sebha': 'السبحة', 'settings': 'الإعدادات'}.entries)
          NavigationDestination(icon: icon(e.key, 30), label: e.value)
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
      ('f00', 'أوقات الصلاة', page('أوقات الصلاة', const Adjust())),
      ('f01', 'القبلة', page('القبلة', Center(child: Text('${Qibla(coords).direction.toStringAsFixed(1)}°\nمن الشمال مع عقارب الساعة', textAlign: TextAlign.center, style: const TextStyle(fontSize: 28))))),
      ('f10', 'القرآن المسموع', const QuranList(audio: true)),
      ('f12', 'خلفيات وأصوات', const Sounds()),
    ];
    return page('المؤذن', ListView(padding: const EdgeInsets.all(12), children: [
      Text('${MaterialLocalizations.of(c).formatFullDate(now)}\n${HijriCalendar.fromDate(now).toFormat('dd MMMM yyyy')} هـ', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.8)),
      Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(24), border: Border.all(color: gold, width: 2)),
        child: Column(children: [
          Text('الصلاة القادمة: ${names[i]}', style: const TextStyle(color: Colors.white, fontSize: 18)),
          Text(left, textDirection: TextDirection.ltr, style: const TextStyle(color: gold, fontSize: 42, fontWeight: FontWeight.bold)),
        ])),
      for (var k = 0; k < 6; k++) card(ListTile(dense: true, title: Text(names[k]), trailing: Text(TimeOfDay.fromDateTime(t[k]).format(c)))),
      GridView.count(crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: .75, children: [
        for (final f in features) InkWell(onTap: () => open(c, f.$3), child: Column(children: [icon(f.$1, 70), Text(f.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))]))
      ]),
    ]));
  }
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

  @override
  Widget build(BuildContext c) => ValueListenableBuilder(valueListenable: refresh, builder: (c, _, __) => page('ضبط أوقات الصلاة', ListView(padding: const EdgeInsets.all(8), children: [
    card(SwitchListTile(title: const Text('تلقائي (GPS)'), value: p.getBool('gps') ?? false, onChanged: (v) => v ? locate(c) : save('gps', false))),
    for (final d in [('المدينة', 'city', cities.keys, 'القاهرة'), ('طريقة الحساب', 'method', methods.keys, 'الهيئة المصرية')])
      card(ListTile(title: Text(d.$1), subtitle: DropdownButton<String>(isExpanded: true, value: p.getString(d.$2) ?? d.$4,
        items: [for (final x in d.$3) DropdownMenuItem(value: x, child: Text(x))], onChanged: (v) => save(d.$2, v!)))),
    card(SwitchListTile(title: const Text('العصر على المذهب الحنفي'), value: p.getBool('hanafi') ?? false, onChanged: (v) => save('hanafi', v))),
    for (var i = 0; i < 6; i++) card(ListTile(title: Text(names[i]), trailing: Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(icon: const Icon(Icons.remove_circle, color: green), onPressed: () => save('off$i', (p.getInt('off$i') ?? 0) - 1)),
      Text('${p.getInt('off$i') ?? 0} د', textDirection: TextDirection.ltr),
      IconButton(icon: const Icon(Icons.add_circle, color: gold), onPressed: () => save('off$i', (p.getInt('off$i') ?? 0) + 1)),
    ]))),
  ])));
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

  @override
  Widget build(BuildContext c) => page('أصوات الأذان', ListView(children: [
    for (var i = 0; i < 6; i++)
      if (i != 1) card(ListTile(title: Text('أذان ${names[i]}'), subtitle: DropdownButton<String>(isExpanded: true,
        value: sounds.keys.firstWhere((k) => sounds[k] == soundOf(i)),
        items: [for (final k in sounds.keys) DropdownMenuItem(value: k, child: Text(k))],
        onChanged: (v) async { await save('snd$i', v!); if (mounted) setState(() {}); }),
        trailing: IconButton(icon: const Icon(Icons.play_circle, color: green), onPressed: () {
          final x = soundOf(i);
          player.play(x.startsWith('assets/') ? AssetSource(x.substring(7)) : DeviceFileSource(x));
        }))),
    TextButton(onPressed: player.stop, child: const Text('إيقاف المعاينة')),
    card(ListTile(leading: const Icon(Icons.folder_open), title: const Text('إضافة أذان من الهاتف'), onTap: pick)),
    card(ListTile(leading: const Icon(Icons.download), title: const Text('تحميل أذان من رابط'), onTap: download)),
  ]));
}

class QuranList extends StatelessWidget {
  final bool audio;
  const QuranList({super.key, this.audio = false});
  @override
  Widget build(BuildContext c) {
    final last = p.getInt('mark');
    return page(audio ? 'القرآن المسموع' : 'القرآن الكريم', ListView.builder(itemCount: 114, itemBuilder: (c, i) => card(ListTile(
      leading: CircleAvatar(backgroundColor: green, foregroundColor: gold, child: Text('${i + 1}')),
      title: Text('سورة ${q.getSurahNameArabic(i + 1)}'),
      trailing: last == i + 1 ? const Icon(Icons.bookmark, color: gold) : null,
      onTap: () => open(c, audio ? Listen(i + 1) : Reader(i + 1))))));
  }
}

Map<String, String>? _quran;
Future<Map<String, String>> loadQuran() async => _quran ??= {
      for (final v in jsonDecode(await rootBundle.loadString('assets/quran.json'))['verses'])
        v['verse_key'] as String: v['text_uthmani'] as String
    };

class Reader extends StatefulWidget {
  final int s;
  const Reader(this.s, {super.key});
  @override
  State<Reader> createState() => _Reader();
}

class _Reader extends State<Reader> {
  double size = p.getDouble('font') ?? 24;
  @override
  Widget build(BuildContext c) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(title: Text('سورة ${q.getSurahNameArabic(s)}'), actions: [
        IconButton(icon: const Icon(Icons.headphones), onPressed: () => open(c, Listen(s))),
        IconButton(icon: const Icon(Icons.bookmark_add), onPressed: () { save('mark', s); toast(c, 'تم حفظ الموضع'); }),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (s != 1 && s != 9) Text(q.basmala, textAlign: TextAlign.center, style: TextStyle(fontSize: size)),
        FutureBuilder(future: loadQuran(), builder: (c, snap) => snap.hasData
            ? Text([for (var v = 1; v <= q.getVerseCount(s); v++) '${snap.data!['$s:$v']} ${q.getVerseEndSymbol(v)}'].join(' '),
                textAlign: TextAlign.justify, style: TextStyle(fontSize: size, height: 2))
            : const Center(child: CircularProgressIndicator())),
      ]),
      bottomNavigationBar: SafeArea(child: Slider(min: 18, max: 40, value: size, onChanged: (v) { setState(() => size = v); p.setDouble('font', v); })),
    );
  }
}

class Listen extends StatefulWidget {
  final int s;
  const Listen(this.s, {super.key});
  @override
  State<Listen> createState() => _Listen();
}

class _Listen extends State<Listen> {
  bool playing = false;
  @override
  void dispose() { player.stop(); super.dispose(); }
  @override
  Widget build(BuildContext c) => page('القرآن المسموع', Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
    icon('f10', 180),
    Text('سورة ${q.getSurahNameArabic(widget.s)}', style: const TextStyle(fontSize: 26)),
    const Text('مشاري العفاسي (يتطلب إنترنت)'),
    IconButton(iconSize: 80, color: green, icon: Icon(playing ? Icons.pause_circle : Icons.play_circle), onPressed: () async {
      try {
        playing ? await player.pause() : await player.play(UrlSource(q.getAudioURLBySurah(widget.s)));
        if (mounted) setState(() => playing = !playing);
      } catch (_) {
        if (c.mounted) toast(c, 'تعذر تشغيل الصوت');
      }
    }),
  ])));
}

const azkar = {
  'أذكار الصباح': [('أصبحنا وأصبح الملك لله، والحمد لله', 1), ('سبحان الله وبحمده', 100), ('أعوذ بكلمات الله التامات من شر ما خلق', 3)],
  'أذكار المساء': [('أمسينا وأمسى الملك لله، والحمد لله', 1), ('بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم', 3), ('أعوذ بكلمات الله التامات من شر ما خلق', 3)],
  'أذكار بعد الصلاة': [('أستغفر الله', 3), ('سبحان الله', 33), ('الحمد لله', 33), ('الله أكبر', 33)],
  'أذكار النوم والاستيقاظ': [('باسمك اللهم أموت وأحيا', 1), ('الحمد لله الذي أحيانا بعد ما أماتنا وإليه النشور', 1)],
};

class Azkar extends StatelessWidget {
  const Azkar({super.key});
  @override
  Widget build(BuildContext c) => page('الأذكار اليومية', ListView(children: [
    for (final e in azkar.entries) card(ListTile(leading: icon('f13'), title: Text(e.key),
      onTap: () => open(c, Zikr(e.key, e.value))))
  ]));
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
      onTap: () => setState(() { if (done[i] < widget.list[i].$2) done[i]++; })))
  ]));
}

class Sebha extends StatefulWidget {
  const Sebha({super.key});
  @override
  State<Sebha> createState() => _Sebha();
}

class _Sebha extends State<Sebha> {
  int n = 0, total = p.getInt('total') ?? 0;
  String word = 'سبحان الله';
  @override
  Widget build(BuildContext c) => Scaffold(backgroundColor: green, appBar: AppBar(title: const Text('السبحة الإلكترونية')),
    body: Center(child: SingleChildScrollView(child: Column(children: [
      Text('مجموع التسبيحات: $total', style: const TextStyle(color: Colors.white)),
      const SizedBox(height: 24),
      SizedBox.square(dimension: 200, child: Stack(fit: StackFit.expand, children: [
        CircularProgressIndicator(value: (n % 33) / 33, strokeWidth: 10, color: gold, backgroundColor: Colors.white24),
        Center(child: Text('$n', style: const TextStyle(color: gold, fontSize: 56))),
      ])),
      Text(word, style: const TextStyle(color: gold, fontSize: 28, height: 3)),
      FilledButton(style: FilledButton.styleFrom(backgroundColor: gold, minimumSize: const Size(240, 60)),
        onPressed: () { HapticFeedback.lightImpact(); setState(() { n++; total++; }); p.setInt('total', total); },
        child: const Text('اضغط للتسبيح')),
      TextButton(onPressed: () => setState(() => n = 0), child: const Text('إعادة ضبط', style: TextStyle(color: Colors.white))),
      Wrap(spacing: 8, children: [for (final w in ['سبحان الله', 'الحمد لله', 'الله أكبر', 'أستغفر الله'])
        ChoiceChip(label: Text(w), selected: word == w, onSelected: (_) => setState(() { word = w; n = 0; }))]),
    ]))));
}

class Settings extends StatelessWidget {
  const Settings({super.key});
  @override
  Widget build(BuildContext c) => page('الإعدادات', ListView(padding: const EdgeInsets.all(8), children: [
    card(SwitchListTile(title: const Text('تنبيهات الأذان'), value: p.getBool('notify') ?? true, onChanged: (v) => save('notify', v))),
    card(ListTile(leading: icon('f23'), title: const Text('الموقع وطريقة الحساب'), onTap: () => open(c, const Adjust()))),
    card(ListTile(leading: icon('f11'), title: const Text('خلفيات وأصوات الأذان'), onTap: () => open(c, const Sounds()))),
    card(ListTile(leading: const Icon(Icons.support_agent, color: green), title: const Text('الدعم عبر واتساب'), subtitle: const Text('01156595034'),
      onTap: () => link('https://wa.me/201156595034'))),
    card(ListTile(leading: const Icon(Icons.system_update, color: green), title: const Text('التحقق من التحديثات'), onTap: () => checkUpdate(c, manual: true))),
    const Padding(padding: EdgeInsets.all(20), child: Text('الإصدار $version', textAlign: TextAlign.center)),
  ]));
}
