// Oyun testi ekran görüntüleri: oyunun masası oyuncu gözüyle (açılış, ihale,
// el ortası, el sonu tablosu) telefon ve tablette; bütün el motorun botuyla
// oynanır. Yalnız "shots" işinde çalışır: flutter test --tags shots --run-skipped
@Tags(['shots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/app/studio_look.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/experience/extras.dart';
import 'package:studio_core/experience/prefs.dart';

Future<void> _fonts() async {
  Future<void> load(String family, Iterable<File> files) async {
    final l = FontLoader(family);
    var n = 0;
    for (final f in files) {
      if (!f.existsSync()) continue;
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      n++;
    }
    if (n > 0) await l.load();
  }

  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final mf = Directory('${artifacts.path}/material_fonts');
  if (mf.existsSync()) {
    final all = mf.listSync().whereType<File>().toList();
    await load('Roboto', all.where((f) => f.path.contains('Roboto-') && f.path.endsWith('.ttf')));
    await load('MaterialIcons', all.where((f) => f.path.contains('MaterialIcons')));
  }
  const noto = '/usr/share/fonts/truetype/noto';
  await load('Noto Naskh Arabic', [File('$noto/NotoNaskhArabic-Regular.ttf'), File('$noto/NotoNaskhArabic-Bold.ttf')]);
  await load('Noto Sans CJK JP', [File('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc')]);
}

final _shotKey = GlobalKey();
RoundResult? _finished;

Widget _host(Widget child, String lang) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: lang == 'ar' ? 'Noto Naskh Arabic' : (lang == 'ja' ? 'Noto Sans CJK JP' : 'Roboto'),
        extensions: [StudioLook.fromSeed(const Color(0xFFB5563A))],
      ),
      home: RepaintBoundary(
        key: _shotKey,
        child: Scaffold(
          backgroundColor: const Color(0xFF1A2348),
          body: SafeArea(
            child: Directionality(
              textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
              child: child,
            ),
          ),
        ),
      ),
    );

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump(const Duration(milliseconds: 50));
  await t.runAsync(() async {
    final b = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_dir).createSync(recursive: true);
    File('$_dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// Oyunu [ms] boyunca ilerlet (botlar ve animasyonlar).

final _dir = Platform.environment['SHOTS_DIR'] ?? 'build/shots';

PlayContext _ctx(GeneratedLevel gl, String lang, PlayPrefs p) => PlayContext(
      extrasOrNull: PlayExtras(lang: lang, prefs: p),
      spec: gl.spec,
      generated: gl,
      resume: const {},
      pieceColors: const [Color(0xFF3075C4), Color(0xFF2BB3B1)],
      background: const [Color(0xFF1A2E5C), Color(0xFF3A6FC4)],
      colorBlind: false,
      reducedMotion: true,
      leftHanded: false,
      lang: lang,
      t: (k, [p = const {}]) => k,
      finish: (r) => _finished = r,
      saveResume: (_) {},
      requestHint: () async => true,
      requestBooster: () async => true,
      requestContinue: () async => false,
      sfx: (_) {},
    );

Future<void> _run(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(_fonts);
  GeneratedLevel lv(GameRules r, String id) => r.build(LevelPlanner(gameId: id, optionalMechanics: const []).spec(3));
  final scenes = <(String, GameRules, String, Size, PlayPrefs)>[
    ('batak_tek_el_sesli_tr', TrickGameRules(gameId: 'oyun-batak', rulesFor: (_) => const BatakRules()), 'tr',
        const Size(393, 852), PlayPrefs(oneHand: true, voiceCommands: true, speed: GameSpeed.instant)),
    ('whist_sesli_ar', TrickGameRules(gameId: 'oyun-whist', rulesFor: (_) => const WhistRules()), 'ar',
        const Size(393, 852), PlayPrefs(voiceCommands: true, speed: GameSpeed.instant)),
    ('king_tablet_tr', TrickGameRules(gameId: 'oyun-king', rulesFor: (_) => const KingRules()), 'tr',
        const Size(1280, 800), PlayPrefs(oneHand: true, speed: GameSpeed.instant)),
    ('okey_sesli_ja', TableGameRules(gameId: 'oyun-okey', rulesFor: (_) => const OkeyRules(), aiScale: 0.1, quickValidate: true),
        'ja', const Size(393, 852), PlayPrefs(voiceCommands: true, speed: GameSpeed.instant)),
    ('pisti_tek_el_tr', TableGameRules(gameId: 'oyun-pisti', rulesFor: (_) => const PistiRules()), 'tr',
        const Size(393, 852), PlayPrefs(oneHand: true, voiceCommands: true, speed: GameSpeed.instant)),
  ];
  for (final (name, rules, lang, size, prefs) in scenes) {
    testWidgets('ek6 görüntü: $name', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final gl = lv(rules, name);
      final ctx = _ctx(gl, lang, prefs);
      final view = rules is TrickGameRules ? TrickView(ctx: ctx) : TableView(ctx: ctx);
      await t.pumpWidget(_host(view, lang));
      await _run(t, 3000);
      await _shot(t, name);
      await t.pumpWidget(const SizedBox());
      await _run(t, 3000);
    }, tags: ['shots']);
  }
}
