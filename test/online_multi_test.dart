// Çok istemcili çevrimiçi masa: 2–4 başsız istemci aynı masaya oturur ve
// gerçek masa görünümleriyle (TableView / TrickView) maçı sonuna kadar oynar.
// Ağ: studio_core'un bellek içi sunucusu (Firestore düzeni ve kurallarının
// aynısı). Oyuncular sıra süresi dolunca (TurnClock) yapay zekâyla oynar;
// botları ev sahibi oynar. Kopma → bot devralması → geri dönüş, uygulamanın
// kapanıp açılması, gecikme ve Arapça (RTL) masa da denenir.
@Tags(['online'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/app/turn_clock.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/online/online.dart';
import 'package:studio_core/online/online_service.dart';
import 'package:studio_core/online/online_testing.dart';

PlayContext _ctx(GeneratedLevel gl, OnlineMatchLink link, String lang, void Function(RoundResult) fin) => PlayContext(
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
      finish: fin,
      saveResume: (_) {},
      requestHint: () async => false,
      requestBooster: () async => false,
      requestContinue: () async => false,
      sfx: (_) {},
      // PlayScreen'in çevrimiçi koltuk rolleri ile aynı.
      seats: [
        for (var i = 0; i < link.names.length; i++)
          i == link.mySeat ? SeatRole.local : (link.names[i].isEmpty ? SeatRole.ai : SeatRole.remote)
      ],
      match: link,
    );

class _Case {
  final String name;
  final GameRules rules;
  final int seats, humans;
  final Widget Function(PlayContext) view;
  const _Case(this.name, this.rules, this.seats, this.humans, this.view);
}

final _cases = [
  _Case('Pişti 2', TableGameRules(gameId: 'oyun-pisti', rulesFor: (_) => const PistiRules()), 2, 2, (c) => TableView(ctx: c)),
  _Case('Okey 4', TableGameRules(gameId: 'oyun-okey', rulesFor: (_) => const OkeyRules(), aiScale: 0.1), 4, 4,
      (c) => TableView(ctx: c)),
  _Case('101 Okey 2+2 bot', TableGameRules(gameId: 'oyun-101-okey', rulesFor: (_) => const Okey101Rules(), aiScale: 0.1), 4, 2,
      (c) => TableView(ctx: c)),
  _Case('Batak 3+1 bot', TrickGameRules(gameId: 'oyun-batak', rulesFor: (_) => const BatakRules()), 4, 3, (c) => TrickView(ctx: c)),
  _Case('King 2+2 bot', TrickGameRules(gameId: 'oyun-king', rulesFor: (_) => const KingRules()), 4, 2, (c) => TrickView(ctx: c)),
  _Case('Trix 2+2 bot', TrixGameRules(gameId: 'oyun-trix'), 4, 2,
      (c) => c.generated.puzzle is TableLevel ? TableView(ctx: c) : TrickView(ctx: c)),
  _Case('Snap 2 (gerçek zamanlı)', RealtimeRules(gameId: 'oyun-snap', kind: RtKind.snap), 2, 2, (c) => RealtimeView(ctx: c)),
  _Case('Hız 2 (gerçek zamanlı)', RealtimeRules(gameId: 'oyun-hiz', kind: RtKind.speed), 2, 2, (c) => RealtimeView(ctx: c)),
  _Case('Nertz 2 (gerçek zamanlı)', RealtimeRules(gameId: 'oyun-nertz', kind: RtKind.nertz), 2, 2, (c) => RealtimeView(ctx: c)),
  _Case('Kemps 4 (gerçek zamanlı)', RealtimeRules(gameId: 'oyun-kemps', kind: RtKind.kemps), 4, 4, (c) => RealtimeView(ctx: c)),
];

/// Masadaki istemcilerin ekranları (yan yana); null: uygulaması kapalı.
class _Rig {
  final OnlineTestTable t;
  final GeneratedLevel gl;
  final _Case c;
  final String lang;
  final List<OnlineMatchLink?> links;
  final List<int> gen;
  final List<RoundResult?> results;
  _Rig(this.t, this.gl, this.c, this.lang)
      : links = [for (var i = 0; i < t.matches.length; i++) t.link(i)],
        gen = List.filled(t.matches.length, 0),
        results = List.filled(t.matches.length, null) {
    for (var i = 0; i < links.length; i++) {
      watch(i);
    }
  }

  /// Ekranı yeniden kurulacak istemciler (OnlineTable._resync'in aynısı:
  /// hamlesi reddedilen cihaz masayı sunucudaki geçmişten yeniden kurar).
  final Set<int> stale = {};
  int resyncs = 0;

  void watch(int i) {
    final m = links[i]?.m;
    m?.rejections.listen((_) async {
      if (links[i]?.m != m || resyncs > 20) return;
      final fresh = await t.backends[i].rejoin(t.matchId, ended: true);
      if (fresh == null) return;
      t.matches[i] = fresh;
      links[i] = OnlineMatchLink(fresh);
      gen[i]++;
      resyncs++;
      stale.add(i);
      watch(i);
    });
  }

  Widget build() => MaterialApp(
        home: Directionality(
          textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: Row(children: [
            for (var i = 0; i < links.length; i++)
              Expanded(
                child: links[i] == null
                    ? const SizedBox()
                    : KeyedSubtree(
                        key: ValueKey('c$i-${gen[i]}'),
                        child: c.view(_ctx(gl, links[i]!, lang, (r) => results[i] = r)),
                      ),
              ),
          ]),
        ),
      );

  bool get done => t.status == MatchStatus.done && [for (var i = 0; i < links.length; i++) if (links[i] != null) results[i]].every((r) => r != null);
}

Future<_Rig> _open(WidgetTester tester, _Case c, {String lang = 'tr', List<String>? names}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(420.0 * c.humans, 820);
  addTearDown(tester.view.reset);
  TurnClock.seconds = 1;
  RealtimeView.autopilot = true;
  final t = await OnlineTestTable.open(gameId: c.rules.gameId, seats: c.seats, humans: c.humans, names: names);
  final spec = LevelPlanner(gameId: c.rules.gameId, optionalMechanics: const []).run(GameModeId.online, t.seed, difficulty: 4);
  final gl = c.rules.build(spec);
  final rig = _Rig(t, gl, c, lang);
  await tester.pumpWidget(rig.build());
  return rig;
}

Future<void> _play(WidgetTester tester, _Rig rig, {int maxSeconds = 7200, Future<void> Function(int sec)? at}) async {
  var ms = 0;
  while (!rig.done && ms < maxSeconds * 1000) {
    await tester.pump(const Duration(milliseconds: 250));
    ms += 250;
    if (rig.stale.isNotEmpty) {
      rig.stale.clear();
      await tester.pumpWidget(rig.build());
    }
    if (at != null && ms % 1000 == 0) await at(ms ~/ 1000);
  }
  expect(rig.done, isTrue, reason: '${rig.c.name}: maç ${maxSeconds}s içinde bitmedi (hamle: ${rig.t.moveCount})');
  // Ayrışma denetimi: iki cihaz aynı maçı gördüyse en çok bir taraf kazanır
  // (eşli oyunlarda bir takım: en çok iki insan).
  final w = rig.t.winner;
  expect(w, greaterThanOrEqualTo(-1));
  final winners = [for (final r in rig.results) if (r != null && r.won) r].length;
  expect(winners, lessThanOrEqualTo(rig.c.seats == 4 && rig.c.humans == 4 ? 2 : 1), reason: '${rig.c.name}: cihazlar farklı kazanan gördü');
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  tearDown(() {
    TurnClock.seconds = 30;
    RealtimeView.autopilot = false;
  });

  for (final c in _cases) {
    testWidgets('${c.name}: maç sonuna kadar, herkes aynı masayı görür', (tester) async {
      final rig = await _open(tester, c);
      await _play(tester, rig);
      expect(rig.t.rejected, isEmpty, reason: 'kural dışı/çakışan yazma olmamalı');
    });
  }

  testWidgets('Pişti: kopma → ev sahibi botla oynar → geri dönüş', (tester) async {
    final rig = await _open(tester, _cases[0]);
    var dropped = false, back = false;
    await _play(tester, rig, at: (sec) async {
      if (sec == 6 && !dropped) {
        dropped = true;
        rig.t.drop(1);
      }
      if (sec == 10 && dropped && !back) {
        // 50 sn sunucu saati: misafirin kalp atışı eskidi, ev sahibi devralır.
        rig.t.advance(const Duration(seconds: 50));
      }
      if (sec == 40 && !back) {
        back = true;
        await rig.t.back(1);
      }
    });
  });

  testWidgets('Batak: uygulama kapanıp açılır, geçmiş hamlelerle sürer', (tester) async {
    final rig = await _open(tester, _cases[3]);
    var killed = false, resumed = false;
    await _play(tester, rig, at: (sec) async {
      if (sec == 8 && !killed) {
        killed = true;
        rig.t.kill(2);
        rig.links[2] = null;
        await tester.pumpWidget(rig.build());
        rig.t.advance(const Duration(seconds: 50));
      }
      if (sec == 30 && killed && !resumed) {
        resumed = true;
        final l = await rig.t.resume(2);
        if (l != null) {
          rig.links[2] = l;
          rig.watch(2);
          rig.gen[2]++;
          await tester.pumpWidget(rig.build());
        }
      }
    });
  });

  testWidgets('Okey: gecikme (40 ms) ve Arapça (RTL) masa', (tester) async {
    final rig = await _open(tester, _cases[1], lang: 'ar', names: ['نسر', 'Mavi Tilki', '鷹', 'Ada']);
    rig.t.latency = const Duration(milliseconds: 40);
    await _play(tester, rig);
  });

  testWidgets('Snap: ev sahibi kopar, misafir devralır, ev sahibi geri döner', (tester) async {
    final rig = await _open(tester, _cases.firstWhere((c) => c.name.startsWith('Snap')));
    var dropped = false, back = false;
    await _play(tester, rig, maxSeconds: 1200, at: (sec) async {
      if (sec == 10 && !dropped) {
        dropped = true;
        rig.t.drop(0);
      }
      if (sec == 20 && !back) {
        back = true;
        await rig.t.back(0);
      }
    });
  });

  testWidgets('Hız: 60 ms gecikme ve Arapça masa', (tester) async {
    final rig = await _open(tester, _cases.firstWhere((c) => c.name.startsWith('Hız')), lang: 'ar', names: ['نسر', 'Ada']);
    rig.t.latency = const Duration(milliseconds: 60);
    await _play(tester, rig, maxSeconds: 1200);
  });

  testWidgets('Okey: sıra süresi tur başına (çek + at aynı sürede)', (tester) async {
    TurnClock.seconds = 30;
    final rig = await _open(tester, _cases.firstWhere((c) => c.name.startsWith('Okey')));
    TurnClock.seconds = 30;
    // İlk sıra 0. koltukta: 31 sn içinde tek bir tur (çek + at) bitmeli, ikinci
    // eylem için süre baştan başlamamalı.
    // 4 oyuncu da ilgilenmiyor: 1. sıra yalnız taş atar, sonrakiler çek + at.
    // Maç biçimi ekranı 15 sn bekler. Tur başına 30 sn: ~150 sn'de en az
    // 1 + 3×2 = 7 hamle (eylem başına süre olsaydı ~225 sn gerekirdi).
    for (var i = 0; i < 4 * 150; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(rig.t.moveCount, greaterThanOrEqualTo(7));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
