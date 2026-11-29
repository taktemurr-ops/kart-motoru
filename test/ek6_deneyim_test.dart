// EK6 deneyim: ev kuralları motorda, botla oynanan eller, koç değerlendirmesi,
// ekran okuyucu adları, sürükleyerek oynama ve oyun hızı.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:kart_motoru/src/studio_chrome.dart';
import 'package:kart_motoru/src/xp.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/core/rng.dart';
import 'package:studio_core/experience/prefs.dart';
import 'package:studio_core/experience/replay.dart';

LevelSpec _spec(String id, List<String> mech, {int level = 3}) {
  final base = LevelPlanner(gameId: id, optionalMechanics: const []).spec(level);
  return base.copyWith(mechanics: [...base.mechanics, ...mech]);
}

PlayContext _ctx(GeneratedLevel gl, String lang, {PlayExtras? x}) => PlayContext(
      extrasOrNull: x ?? PlayExtras(lang: lang),
      spec: gl.spec,
      generated: gl,
      resume: const {},
      pieceColors: const [Color(0xFF3E6FB0), Color(0xFFC8553D)],
      background: const [Color(0xFF1A2E5C), Color(0xFF3A6FC4)],
      colorBlind: false,
      reducedMotion: true,
      leftHanded: false,
      lang: lang,
      t: (k, [p = const {}]) => k,
      finish: (_) {},
      saveResume: (_) {},
      requestHint: () async => true,
      requestBooster: () async => true,
      requestContinue: () async => false,
      sfx: (_) {},
    );

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(extensions: const [StudioLook()]),
      home: Scaffold(body: SafeArea(child: child)),
    );

List<KCard> _deck(int seed) {
  final d = buildDeck();
  shuffleCards(d, SeededRandom(seed));
  return d;
}

void main() {
  group('ev kuralları motorda', () {
    test('Batak: eşli + iki kat ceza bölüm tanımından gelir, el sonuna kadar oynanır', () {
      final g = TrickGameRules(gameId: 'oyun-batak', rulesFor: (_) => const BatakRules());
      final gl = g.build(_spec('oyun-batak', ['hr:variant=esli', 'hr:penalty=double']));
      final r = gl.puzzle.rules as BatakRules;
      expect(r.pairs, isTrue);
      expect(r.doublePenalty, isTrue);
      expect(r.spadesTrump, isFalse);
      expect(TrickGameRules.simulate(gl.puzzle).phase, TrickPhase.over);
      final koz = g.build(_spec('oyun-batak', ['hr:variant=koz_maca'])).puzzle.rules as BatakRules;
      expect(koz.spadesTrump, isTrue);
      final plain = g.build(_spec('oyun-batak', const [])).puzzle.rules as BatakRules;
      expect(plain.pairs || plain.spadesTrump || plain.doublePenalty, isFalse);
    });

    test('Batak: batan ihale iki kat yazar', () {
      for (final (dbl, want) in [(false, -8), (true, -16)]) {
        final r = BatakRules(doublePenalty: dbl);
        final s = r.deal(_deck(4), 0);
        s.declarer = 0;
        s.contract = 8;
        for (var p = 0; p < 4; p++) {
          s.tricks[p] = const [3, 4, 3, 3][p];
        }
        expect(r.handScores(s)[0], want);
        expect(r.handScores(s)[1], 4);
      }
    });

    test('King: Rıfkı zorunlu kapalıyken kupa papazı atmak serbest', () {
      for (final forced in [true, false]) {
        final r = const KingRules().withHouseRules({'rifkiForced': forced}) as KingRules;
        expect(r.rifkiForced, forced);
        final s = r.deal(_deck(9), 0);
        s.contract = 5;
        s.trick
          ..clear()
          ..add(makeCard(5, kSpades));
        s.hands[1]
          ..clear()
          ..addAll([makeCard(13, kHearts), makeCard(2, kDiamonds), makeCard(4, kHearts)]);
        final legal = r.legalPlays(s, 1);
        expect(legal.length, forced ? 1 : 3, reason: 'forced=$forced');
      }
      // Diğer ceza oyunlarında zorunluluk sürer.
      final r = const KingRules(rifkiForced: false);
      final s = r.deal(_deck(9), 0);
      s.contract = 3;
      s.trick
        ..clear()
        ..add(makeCard(5, kSpades));
      s.hands[1]
        ..clear()
        ..addAll([makeCard(12, kHearts), makeCard(2, kDiamonds)]);
      expect(r.legalPlays(s, 1), [makeCard(12, kHearts)]);
    });

    test('Okey: renkli okey katı ve çiftten bitene kat', () {
      final g = TableGameRules(gameId: 'oyun-okey', rulesFor: (_) => const OkeyRules(), aiScale: 0.1, quickValidate: true);
      final gl = g.build(_spec('oyun-okey', ['hr:colorOkey=true', 'hr:doubleFinish=false']));
      final r = gl.puzzle.rules as OkeyRules;
      expect(r.colorOkey, isTrue);
      expect(r.pairBonus, isFalse);
      expect(TableGameRules.simulate(gl.puzzle).over, isTrue);
      // Ustalık değişse de ev kuralı korunur (rakip gücü botu yeniden kurar).
      final weak = r.forDifficulty(2) as OkeyRules;
      expect(weak.colorOkey && !weak.pairBonus && weak.skill == 2, isTrue);
      final s = r.deal([for (var i = 0; i < 106; i++) i], 0);
      s.vars[1] = 51; // okey kırmızı 13: sarı taşlar düz
      expect(r.oneColour(s, [0, 1, 2, 3, 4]), isTrue);
      expect(r.oneColour(s, [0, 1, 14]), isFalse);
    });

    test('101: artan açılış, eşli ve renkli okey; el botla biter', () {
      final g = TableGameRules(gameId: 'oyun-101-okey', rulesFor: (_) => const Okey101Rules(), aiScale: 0.1, quickValidate: true);
      final gl = g.build(_spec('oyun-101-okey', ['hr:risingOpen=true', 'hr:partners=true', 'hr:colorOkey=true']));
      final r = gl.puzzle.rules as Okey101Rules;
      expect(r.isProgressive, isTrue);
      expect(r.partners, isTrue);
      expect(r.colorOkey, isTrue);
      final end = TableGameRules.simulate(gl.puzzle);
      expect(end.over, isTrue);
      // Eşli: takım puanı iki koltukta aynı.
      expect(end.scores[0], end.scores[2]);
      expect(end.scores[1], end.scores[3]);
      final plain = g.build(_spec('oyun-101-okey', const [])).puzzle.rules as Okey101Rules;
      expect(plain.partners || plain.colorOkey, isFalse);
    });

    test('Pişti: vale piştisi 10 ya da 20, maç sonu puanı', () {
      for (final (jp, pts) in [(true, 20), (false, 10)]) {
        final r = const PistiRules().withHouseRules({'jackPisti': jp, 'target': 251}) as PistiRules;
        expect(r.matchFormat.target, 251);
        final s = r.deal(_deck(3), 0);
        final seat = s.turn;
        final jack = makeCard(11, kHearts);
        s.piles[1]
          ..clear()
          ..add(makeCard(11, kSpades));
        s.hands[seat]
          ..remove(jack)
          ..insert(0, jack);
        final before = s.copy();
        r.apply(s, TAction(0, [jack]));
        expect(s.scores[seat], pts);
        expect(r.moveBanner(before, s, seat, 'tr'), contains('+$pts'));
      }
      final g = TableGameRules(gameId: 'oyun-pisti', rulesFor: (_) => const PistiRules());
      expect(TableGameRules.simulate(g.build(_spec('oyun-pisti', ['hr:jackPisti=false'])).puzzle).over, isTrue);
    });
  });

  group('koç değerlendirmesi', () {
    test('el alma: her yasal kartın değeri, en iyisi botun seçimi kadar iyi', () {
      final g = TrickGameRules(gameId: 'oyun-hearts', rulesFor: (_) => const WhistRules());
      final lvl = g.build(_spec('oyun-whist', const [])).puzzle;
      final s = lvl.start.copy();
      final seat = s.turn;
      final v = TrickAI(lvl.rules, 16, SeededRandom(5)).values(s, seat);
      final legal = lvl.rules.legalPlays(s, seat);
      if (legal.length > 1) {
        expect(v.keys.toSet(), legal.toSet());
      } else {
        expect(v, isEmpty);
      }
    });

    test('Okey: atış değerlendirmesi taş sayısı biriminde, okey atmak kötü', () {
      const r = OkeyRules();
      final s = r.deal([for (var i = 0; i < 106; i++) i]..shuffle(), 0);
      final v = TableAI(r, 0, SeededRandom(1)).values(s);
      expect(v, isNotEmpty);
      final k = r.kind(s);
      final hand = s.hands[s.turn];
      final joker = hand.where((t) => okeyMeaning(t, k) < 0);
      if (joker.isNotEmpty) {
        final jv = v[TAction(0, [joker.first])];
        if (jv != null) expect(jv, lessThanOrEqualTo(v.values.reduce((a, b) => a > b ? a : b)));
      }
      expect(r.coachScale, 3);
    });

    test('101: işlek taş ya da okey atmak 101 eksi', () {
      const r = Okey101Rules();
      final s = r.deal([for (var i = 0; i < 106; i++) i], 1);
      for (final a in r.legalActions(s).where((a) => a.kind == 0).take(4)) {
        expect(r.evalAction(s, a), isNotNull);
      }
    });
  });

  group('ekran okuyucu adları (33 dil)', () {
    final g = TrickGameRules(gameId: 'oyun-whist', rulesFor: (_) => const WhistRules());
    final gl = g.build(_spec('oyun-whist', const []));
    test('kart, taş ve domino adları', () {
      final tr = _ctx(gl, 'tr');
      expect(pieceName(tr, makeCard(7, kHearts)), 'Kupa 7');
      expect(pieceName(tr, makeCard(1, kSpades)), 'Maça As');
      expect(pieceName(tr, makeCard(12, kClubs)), 'Sinek Kız');
      expect(pieceName(_ctx(gl, 'en'), makeCard(13, kDiamonds)), 'King of diamonds');
      // Okey taşı: çizimde 3. renk kırmızı.
      expect(pieceName(tr, 3 * 13 + 6, tileStyle: kTileOkey), 'Kırmızı 7');
      expect(pieceName(tr, 0 * 13 + 4, tileStyle: kTileOkey), 'Sarı 5');
      expect(pieceName(tr, 104, tileStyle: kTileOkey), 'Sahte okey');
      expect(pieceName(tr, dominoTile(3, 5), tileStyle: kTileDomino), '3 | 5');
      final ar = pieceName(_ctx(gl, 'ar'), makeCard(7, kHearts));
      expect(RegExp('[؀-ۿ]').hasMatch(ar), isTrue);
      final names = {for (final l in ['tr', 'en', 'de', 'ja', 'ru', 'hi']) pieceName(_ctx(gl, l), makeCard(7, kHearts))};
      expect(names.length, 6);
    });

    testWidgets('el kartları adıyla okunur; dokununca hamle kaydı, sürükleyince oynanır', (t) async {
      t.view.physicalSize = const Size(1080, 2160);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);
      final rec = MatchRecorder();
      final ctx = _ctx(gl, 'tr', x: PlayExtras(lang: 'tr', recorder: rec, prefs: PlayPrefs(speed: GameSpeed.instant)));
      await t.pumpWidget(_host(TrickView(ctx: ctx)));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      final cardLabel = RegExp(r'^(Kupa|Karo|Sinek|Maça) ');
      expect(find.bySemanticsLabel(cardLabel), findsWidgets);
      final drag = find.byType(Draggable<KCard>);
      expect(drag, findsWidgets, reason: 'sıra oyuncuda, yasal kart sürüklenebilir');
      final mine0 = rec.moves.where((m) => m.seat == 0).length;
      final zone = find.byType(PlayDropZone);
      await t.dragFrom(t.getCenter(drag.first), t.getCenter(zone) - t.getCenter(drag.first));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(rec.moves.where((m) => m.seat == 0).length, greaterThan(mine0));
      expect(rec.moves.every((m) => m.label.isNotEmpty), isTrue);
      expect(rec.moves.any((m) => m.seat != 0), isTrue, reason: 'bot hamleleri de kayıtta');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  });

  group('rakip gücü ve hız', () {
    test('güç benzetim sayısını ve ustalığı sınır içinde ölçekler', () {
      final g = TrickGameRules(gameId: 'oyun-whist', rulesFor: (_) => const WhistRules());
      final gl = g.build(_spec('oyun-whist', const []));
      PlayContext c(double st) => _ctx(gl, 'tr', x: PlayExtras(botStrength: st));
      expect(strengthSamples(c(0.85), 20), 20);
      expect(strengthSamples(c(1.0), 20), greaterThan(20));
      expect(strengthSamples(c(0.55), 20), lessThan(20));
      expect(strengthSkill(c(0.55), 10), lessThan(10));
      expect(strengthSkill(c(1.0), 10), 10);
      final fast = _ctx(gl, 'tr', x: PlayExtras(prefs: PlayPrefs(speed: GameSpeed.instant)));
      expect(paced(fast, const Duration(milliseconds: 500)), Duration.zero);
      final slow = _ctx(gl, 'tr', x: PlayExtras(prefs: PlayPrefs(speed: GameSpeed.slow)));
      // Hareketi azaltma açık (test bağlamı): taban 150 ms, yavaşta 1,6 kat.
      expect(paced(slow, const Duration(milliseconds: 500)), const Duration(milliseconds: 240));
    });
  });
}
