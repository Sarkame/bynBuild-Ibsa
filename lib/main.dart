import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const kBlue = Color(0xFF0B2A6F);
const kGold = Color(0xFFFFD98A);
const kPhone = '+251925399360';
const kPhoneRaw = '251925399360';
const kJamaa = "Jamaa'atul Islaamiyyah";

// ---------------------------------------------------------------- models

class Line {
  final bool h;
  final String s;
  Line(this.h, this.s);
}

class Chapter {
  final String title;
  final List<Line> body;
  Chapter(this.title, this.body);
}

class Gosa {
  final int id;
  final String title;
  final String sub;
  final List<Chapter> chapters;
  Gosa(this.id, this.title, this.sub, this.chapters);
}

List<Gosa> parseBook(String raw) {
  final list = jsonDecode(raw) as List;
  return list.map((g) {
    final chapters = (g['chapters'] as List).map((c) {
      final body = (c['body'] as List)
          .map((l) => Line(l['t'] == 'h', l['s'] as String))
          .toList();
      return Chapter(c['title'] as String, body);
    }).toList();
    return Gosa(g['id'] as int, g['title'] as String, g['sub'] as String, chapters);
  }).toList();
}

// ----------------------------------------------------------------- state

class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  final List<Gosa> gosa;
  bool dark;
  double font;
  int lastG;
  int lastC;

  AppState(this.prefs, this.gosa)
      : dark = prefs.getBool('dark') ?? false,
        font = prefs.getDouble('font') ?? 18,
        lastG = prefs.getInt('lg') ?? -1,
        lastC = prefs.getInt('lc') ?? -1;

  List<List<int>> get flat => [
        for (var g = 0; g < gosa.length; g++)
          for (var c = 0; c < gosa[g].chapters.length; c++) [g, c]
      ];

  void setDark(bool v) {
    dark = v;
    prefs.setBool('dark', v);
    notifyListeners();
  }

  void setFont(double v) {
    font = v;
    prefs.setDouble('font', v);
    notifyListeners();
  }

  void setLast(int g, int c) {
    lastG = g;
    lastC = c;
    prefs.setInt('lg', g);
    prefs.setInt('lc', c);
  }

  double pos(int g, int c) => prefs.getDouble('p_${g}_$c') ?? 0;

  void savePos(int g, int c, double f) {
    prefs.setDouble('p_${g}_$c', f.clamp(0.0, 1.0).toDouble());
  }

  void touch() => notifyListeners();
}

// ------------------------------------------------------------------ utils

String norm(String s) =>
    s.toLowerCase().replaceAll('’', "'").replaceAll('‘', "'").replaceAll('`', "'");

bool isArabic(String s) => RegExp(r'[\u0600-\u06FF]').hasMatch(s);

List<TextSpan> highlight(String text, String q, Color bg) {
  final nq = norm(q.trim());
  final n = norm(text);
  if (nq.isEmpty || n.length != text.length) return [TextSpan(text: text)];
  final out = <TextSpan>[];
  var i = 0;
  while (true) {
    final j = n.indexOf(nq, i);
    if (j < 0) {
      out.add(TextSpan(text: text.substring(i)));
      break;
    }
    if (j > i) out.add(TextSpan(text: text.substring(i, j)));
    out.add(TextSpan(
      text: text.substring(j, j + nq.length),
      style: TextStyle(backgroundColor: bg, fontWeight: FontWeight.bold),
    ));
    i = j + nq.length;
  }
  return out;
}

void snack(BuildContext ctx, String msg) {
  ScaffoldMessenger.of(ctx)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}

Future<void> openChapter(BuildContext ctx, AppState st, int g, int c,
    {int? line, String? query}) async {
  await Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => ReaderPage(st: st, g: g, c: c, line: line, query: query)));
  st.touch();
}

ThemeData buildTheme(bool dark) {
  final base = ColorScheme.fromSeed(
    seedColor: kBlue,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final cs = dark
      ? base.copyWith(
          primary: const Color(0xFF8DB0FF),
          onPrimary: const Color(0xFF06133A),
          surface: const Color(0xFF0A1226),
        )
      : base.copyWith(
          primary: kBlue,
          onPrimary: Colors.white,
          surface: const Color(0xFFF4F7FD),
        );
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: cs.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF0B1B45) : kBlue,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );
}

// ------------------------------------------------------------------- main

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = await rootBundle.loadString('assets/book.json');
    runApp(IbsaApp(AppState(prefs, parseBook(raw))));
  } catch (e) {
    runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Dogoggora: appii banuun hin danda\'amne.\n$e'),
          ),
        ),
      ),
    ));
  }
}

class IbsaApp extends StatelessWidget {
  final AppState st;
  const IbsaApp(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => MaterialApp(
        title: 'Ibsa Walaloo',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(false),
        darkTheme: buildTheme(true),
        themeMode: st.dark ? ThemeMode.dark : ThemeMode.light,
        home: Shell(st: st),
      ),
    );
  }
}

// ------------------------------------------------------------ shared UI

class Header extends StatelessWidget {
  final Widget child;
  const Header({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 20, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF0B1B45), Color(0xFF14337F)]
              : const [Color(0xFF0B2A6F), Color(0xFF1B4DB3)],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: child,
    );
  }
}

class JamaaBadge extends StatelessWidget {
  const JamaaBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: kGold.withValues(alpha: 0.8)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.mosque, color: kGold, size: 18),
          SizedBox(width: 8),
          Text(
            kJamaa,
            style: TextStyle(
                color: kGold, fontWeight: FontWeight.w700, letterSpacing: 0.3),
          ),
        ],
      ),
    );
  }
}

class AppFooter extends StatelessWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Divider(color: cs.primary.withValues(alpha: 0.25)),
          const SizedBox(height: 8),
          Text('Eng: Sarkame',
              style: TextStyle(
                  color: cs.primary, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 4),
          Text(kJamaa,
              style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.55), fontSize: 12)),
        ],
      ),
    );
  }
}

class Shell extends StatefulWidget {
  final AppState st;
  const Shell({super.key, required this.st});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    return Scaffold(
      body: IndexedStack(
        index: tab,
        children: [
          HomePage(st: st),
          SearchPage(st: st),
          const AboutPage(),
          const ContactPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Kitaaba'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Barbaadi'),
          NavigationDestination(
              icon: Icon(Icons.info_outline),
              selectedIcon: Icon(Icons.info),
              label: "Waa'ee"),
          NavigationDestination(
              icon: Icon(Icons.chat_outlined),
              selectedIcon: Icon(Icons.chat),
              label: 'Qunnamtii'),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ home

class HomePage extends StatelessWidget {
  final AppState st;
  const HomePage({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasLast = st.lastG >= 0 &&
        st.lastG < st.gosa.length &&
        st.lastC >= 0 &&
        st.lastC < st.gosa[st.lastG].chapters.length;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Header(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Ibsa Walaloo',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800)),
                  ),
                  IconButton(
                    tooltip: 'Halluu halkanii / guyyaa',
                    onPressed: () => st.setDark(!st.dark),
                    icon: Icon(st.dark ? Icons.light_mode : Icons.dark_mode,
                        color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Kitaaba ibsa walaloo fi yeedaloo',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 16),
              const JamaaBadge(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasLast) _continueCard(context, cs),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Gosawwan fi Boqonnaawwan',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: cs.primary)),
              ),
              for (var gi = 0; gi < st.gosa.length; gi++) _gosaCard(context, cs, gi),
              const AppFooter(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _continueCard(BuildContext context, ColorScheme cs) {
    final g = st.lastG, c = st.lastC;
    final p = st.pos(g, c);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: cs.primary.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Icon(Icons.bookmark, color: cs.primary, size: 30),
        title: const Text('Itti fufi dubbisuu',
            style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${st.gosa[g].chapters[c].title} • ${(p * 100).round()}%'),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => openChapter(context, st, g, c),
      ),
    );
  }

  Widget _gosaCard(BuildContext context, ColorScheme cs, int gi) {
    final g = st.gosa[gi];
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      color: cs.primary.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.18)),
      ),
      child: ExpansionTile(
        key: PageStorageKey('gosa$gi'),
        initiallyExpanded: gi == (st.lastG >= 0 ? st.lastG : 0),
        shape: const Border(),
        collapsedShape: const Border(),
        leading: CircleAvatar(
          backgroundColor: cs.primary,
          child: Text('${g.id}',
              style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.bold)),
        ),
        title: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${g.sub}\n${g.chapters.length} Boqonnaa',
            style: const TextStyle(fontSize: 12.5)),
        children: [
          for (var ci = 0; ci < g.chapters.length; ci++)
            ListTile(
              leading: Icon(Icons.menu_book_outlined, color: cs.primary),
              title: Text(g.chapters[ci].title),
              subtitle: Text('Boqonnaa ${ci + 1}'),
              trailing: st.pos(gi, ci) >= 0.98
                  ? Icon(Icons.check_circle, color: cs.primary)
                  : (st.pos(gi, ci) > 0
                      ? Text('${(st.pos(gi, ci) * 100).round()}%',
                          style: TextStyle(color: cs.primary))
                      : null),
              onTap: () => openChapter(context, st, gi, ci),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- reader

class ReaderPage extends StatefulWidget {
  final AppState st;
  final int g;
  final int c;
  final int? line;
  final String? query;
  const ReaderPage(
      {super.key, required this.st, required this.g, required this.c, this.line, this.query});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  final sc = ScrollController();
  final prog = ValueNotifier<double>(0);
  late final List<GlobalKey> keys;

  Chapter get chapter => widget.st.gosa[widget.g].chapters[widget.c];

  @override
  void initState() {
    super.initState();
    keys = List.generate(chapter.body.length, (_) => GlobalKey());
    widget.st.setLast(widget.g, widget.c);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !sc.hasClients) return;
      if (widget.line != null && widget.line! < keys.length) {
        final ctx = keys[widget.line!].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(ctx, alignment: 0.15);
          return;
        }
      }
      final f = widget.st.pos(widget.g, widget.c);
      final max = sc.position.maxScrollExtent;
      if (f > 0 && max > 0) sc.jumpTo((f * max).clamp(0.0, max).toDouble());
    });
  }

  void _save() {
    if (!sc.hasClients) return;
    final max = sc.position.maxScrollExtent;
    final f = max <= 0 ? 1.0 : sc.position.pixels / max;
    widget.st.savePos(widget.g, widget.c, f);
  }

  @override
  void dispose() {
    _save();
    sc.dispose();
    prog.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final flat = widget.st.flat;
    final i = flat.indexWhere((e) => e[0] == widget.g && e[1] == widget.c);
    final n = i + delta;
    if (i < 0 || n < 0 || n >= flat.length) return;
    _save();
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ReaderPage(st: widget.st, g: flat[n][0], c: flat[n][1])));
  }

  void _settings() {
    final st = widget.st;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => ListenableBuilder(
        listenable: st,
        builder: (ctx, _) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Hanga Qubee',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Row(
                children: [
                  const Text('A', style: TextStyle(fontSize: 14)),
                  Expanded(
                    child: Slider(
                      min: 14,
                      max: 32,
                      divisions: 18,
                      value: st.font.clamp(14.0, 32.0).toDouble(),
                      label: st.font.round().toString(),
                      onChanged: st.setFont,
                    ),
                  ),
                  const Text('A', style: TextStyle(fontSize: 26)),
                ],
              ),
              Text('Walaloon faana qalbii dha.',
                  style: TextStyle(fontSize: st.font, height: 1.5)),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Halluu halkanii (Dukkana)'),
                secondary: Icon(st.dark ? Icons.dark_mode : Icons.light_mode),
                value: st.dark,
                onChanged: st.setDark,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final cs = Theme.of(context).colorScheme;
    final flat = st.flat;
    final idx = flat.indexWhere((e) => e[0] == widget.g && e[1] == widget.c);

    return PopScope(
      onPopInvokedWithResult: (didPop, result) => _save(),
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(chapter.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text(st.gosa[widget.g].title,
                    style: const TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Hanga qubee',
                icon: const Icon(Icons.text_fields),
                onPressed: _settings,
              ),
              IconButton(
                tooltip: 'Halluu halkanii / guyyaa',
                icon: Icon(st.dark ? Icons.light_mode : Icons.dark_mode),
                onPressed: () => st.setDark(!st.dark),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(3),
              child: ValueListenableBuilder<double>(
                valueListenable: prog,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 3,
                  backgroundColor: Colors.white24,
                  color: kGold,
                ),
              ),
            ),
          ),
          body: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              final max = n.metrics.maxScrollExtent;
              if (max > 0) prog.value = (n.metrics.pixels / max).clamp(0.0, 1.0).toDouble();
              if (n is ScrollEndNotification) _save();
              return false;
            },
            child: SingleChildScrollView(
              controller: sc,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: SelectionArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < chapter.body.length; i++)
                      _lineWidget(i, chapter.body[i], cs, st.font),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: idx > 0 ? () => _go(-1) : null,
                      icon: const Icon(Icons.chevron_left),
                      label: const Text('Duraa'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: idx >= 0 && idx < flat.length - 1 ? () => _go(1) : null,
                      icon: const Icon(Icons.chevron_right),
                      label: const Text('Itti aanu'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lineWidget(int i, Line l, ColorScheme cs, double font) {
    final ar = isArabic(l.s);
    final isHit = widget.line == i;
    final base = TextStyle(
      fontSize: l.h ? font + 2 : font,
      height: 1.6,
      fontWeight: l.h ? FontWeight.w800 : FontWeight.w400,
      color: l.h ? cs.primary : cs.onSurface,
    );
    final q = widget.query;
    return Container(
      key: keys[i],
      margin: EdgeInsets.only(top: l.h ? 18 : 0, bottom: l.h ? 4 : 2),
      padding: isHit ? const EdgeInsets.all(8) : EdgeInsets.zero,
      decoration: isHit
          ? BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10))
          : null,
      child: Text.rich(
        TextSpan(
          style: base,
          children: (isHit && q != null && q.isNotEmpty)
              ? highlight(l.s, q, kGold.withValues(alpha: 0.7))
              : [TextSpan(text: l.s)],
        ),
        textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
        textAlign: ar ? TextAlign.center : TextAlign.start,
      ),
    );
  }
}

// ---------------------------------------------------------------- search

class _Entry {
  final int g, c, l;
  final String orig, n, chapter;
  _Entry(this.g, this.c, this.l, this.orig, this.n, this.chapter);
}

class SearchPage extends StatefulWidget {
  final AppState st;
  const SearchPage({super.key, required this.st});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final ctl = TextEditingController();
  late final List<_Entry> entries;
  List<_Entry> results = [];
  String q = '';

  @override
  void initState() {
    super.initState();
    entries = [
      for (var g = 0; g < widget.st.gosa.length; g++)
        for (var c = 0; c < widget.st.gosa[g].chapters.length; c++)
          for (var l = 0; l < widget.st.gosa[g].chapters[c].body.length; l++)
            _Entry(g, c, l, widget.st.gosa[g].chapters[c].body[l].s,
                norm(widget.st.gosa[g].chapters[c].body[l].s),
                widget.st.gosa[g].chapters[c].title)
    ];
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _search(String v) {
    final nq = norm(v.trim());
    setState(() {
      q = v.trim();
      results = nq.length < 2
          ? []
          : entries.where((e) => e.n.contains(nq)).take(200).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (q.length < 2) {
      body = _msg(Icons.search, 'Jecha yoo xiqqaate qubee 2 barreessi.', cs);
    } else if (results.isEmpty) {
      body = _msg(Icons.search_off, 'Homaa hin argamne.', cs);
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: results.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Text("Bu'aan: ${results.length}",
                style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700));
          }
          final e = results[i - 1];
          return Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: cs.primary.withValues(alpha: 0.07),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              title: Text.rich(TextSpan(
                  children: highlight(e.orig, q, kGold.withValues(alpha: 0.7))),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${widget.st.gosa[e.g].title} › ${e.chapter}',
                    style: TextStyle(color: cs.primary, fontSize: 12.5)),
              ),
              onTap: () => openChapter(context, widget.st, e.g, e.c,
                  line: e.l, query: q),
            ),
          );
        },
      );
    }

    return Column(
      children: [
        Header(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Barbaadi',
                  style: TextStyle(
                      color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: ctl,
                onChanged: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Kitaaba keessatti barbaadi...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            ctl.clear();
                            _search('');
                          },
                        ),
                  filled: true,
                  fillColor: cs.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  Widget _msg(IconData icon, String text, ColorScheme cs) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: cs.primary.withValues(alpha: 0.5)),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

// ------------------------------------------------------------ about/contact

class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  const _Section({required this.icon, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: cs.primary.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.18)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800, color: cs.primary)),
              ),
            ]),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(height: 1.6, fontSize: 15);
    const features = [
      'Gosawwan fi Boqonnaawwan ofiin addaan baafaman',
      'Kitaaba guutuu keessatti barbaaduu',
      'Hanga qubee jijjiiruu',
      'Halluu halkanii fi guyyaa',
      'Iddoo dubbisaa kuusuu (itti fufuu)',
      'Interneetii malee guutummaan hojjeta',
    ];
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const Header(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Waa'ee Keenya",
                  style: TextStyle(
                      color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              SizedBox(height: 14),
              JamaaBadge(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const _Section(
                icon: Icons.info_outline,
                title: "Waa'ee Appii Kanaa",
                child: Text(
                  "Appiin kun kitaaba \"Ibsa Walaloo\" irraa dubbattoonni Afaan Oromoo "
                  "bu'aa argachuu akka danda'aniif kan hojjetame dha. Kitaabni kun ibsa "
                  "walaloo fi yeedaloo, yaada barreessitootaa fi fakkeenya hedduu of "
                  "keessatti qaba. Kaayyoon keenya ogbarruu Oromoo, keessumaa walaloo "
                  "fi yeedaloo, dhaloota har'aa fi dhaloota itti aanuuf salphaatti "
                  "dhiheessuu dha.",
                  style: style,
                ),
              ),
              _Section(
                icon: Icons.star_outline,
                title: "Amaloota Appii",
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final f in features)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle,
                                size: 18, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 8),
                            Expanded(child: Text(f, style: style)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const _Section(
                icon: Icons.mosque,
                title: kJamaa,
                child: Text(
                  "Kitaabni kun obboloota garaa qulqulluun diinaa fi dhaloota "
                  "tajaajiluuf hojjetan biraa burqe. Rabbiin hojii isaanii irraa "
                  "haa jaallatu.",
                  style: style,
                ),
              ),
              const AppFooter(),
            ],
          ),
        ),
      ],
    );
  }
}

class ContactPage extends StatelessWidget {
  const ContactPage({super.key});

  Future<void> _openWhatsApp(BuildContext ctx) async {
    var ok = false;
    for (final u in [
      'whatsapp://send?phone=$kPhoneRaw',
      'https://wa.me/$kPhoneRaw',
    ]) {
      try {
        ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
      } catch (_) {
        ok = false;
      }
      if (ok) break;
    }
    if (!ok && ctx.mounted) {
      await Clipboard.setData(const ClipboardData(text: kPhone));
      if (ctx.mounted) {
        snack(ctx, "WhatsApp banuun hin danda'amne. Lakkoofsi garagalfameera.");
      }
    }
  }

  Future<void> _copy(BuildContext ctx) async {
    await Clipboard.setData(const ClipboardData(text: kPhone));
    if (ctx.mounted) snack(ctx, 'Lakkoofsi garagalfameera ✓');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const Header(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nu Qunnamaa',
                  style: TextStyle(
                      color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              SizedBox(height: 14),
              JamaaBadge(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _Section(
                icon: Icons.chat,
                title: 'WhatsApp',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Gaaffii, yaada ykn gorsa qabaattan WhatsApp'iin nu qunnamaa.",
                      style: TextStyle(height: 1.6, fontSize: 15),
                    ),
                    const SizedBox(height: 14),
                    SelectableText(kPhone,
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: cs.primary)),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _openWhatsApp(context),
                        icon: const Icon(Icons.chat),
                        label: const Text("WhatsApp'irratti ergi"),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _copy(context),
                        icon: const Icon(Icons.copy),
                        label: const Text('Lakkoofsa garagalchi'),
                      ),
                    ),
                  ],
                ),
              ),
              const AppFooter(),
            ],
          ),
        ),
      ],
    );
  }
}
