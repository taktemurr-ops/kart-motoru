// Sosyal kipler: sıra bekletmeli arkadaş maçı (kopma yok, sıra bildirimi) ve
// izleyici (koltuksuz, eller kapalı, dokunma yok) gerçek masa görünümleriyle.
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

PlayContext _ctx(GeneratedLevel gl, OnlineMatchLink link, void Function(RoundResult) fin) => PlayContext(
      spec: gl.spec,
      generated: gl,
      resume: const {},
      pieceColors: const [Color(0xFF3E6FB0), Color(0xFFC8553D)],
      background: const [Color(0xFF1A2E5C), Color(0xFF3A6FC4)],
      colorBlind: false,
      reducedMotion: true,
      leftHanded: false,
      lang: 'tr',
      t: (k, [p = const {}]) => k,
      finish: fin,
      saveResume: (_) {},
      requestHint: () async => false,
      requestBooster: () async => false,
      requestContinue: () async => false,
      sfx: (_) {},
      seats: [
        for (var i = 0; i < link.names.length; i++)
          i == link.mySeat ? SeatRole.local : (link.names[i].isEmpty ? SeatRole.ai : SeatRole.remote)
      ],
      match: link,
    );

void main() {
  tearDown(() => TurnClock.seconds = 30);

  for (final c in <(String, GameRules, int, int)>[
    ('Pişti', TableGameRules(gameId: 'oyun-pisti', rulesFor: (_) => const PistiRules()), 2, 2),
    ('101 Okey 2+2 bot', TableGameRules(gameId: 'oyun-101-okey', rulesFor: (_) => const Okey101Rules(), aiScale: 0.1), 4, 2),
    ('Batak 2+2 bot', TrickGameRules(gameId: 'oyun-batak', rulesFor: (_) => const BatakRules()), 4, 2),
  ]) {
    testWidgets('${c.$1}: sıra bekletmeli maç sonuna kadar; izleyici aynı masayı eller kapalı izler', (tester) async {
      expect(c.$2.asyncPlay && c.$2.spectate && c.$2.nearbyPlay, isTrue);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1260, 820);
      addTearDown(tester.view.reset);
      TurnClock.seconds = 1;
      final t = await OnlineTestTable.open(gameId: c.$2.gameId, seats: c.$3, humans: c.$4, async: true);
      expect(t.matches.first.isAsync, isTrue);
      expect(t.status, MatchStatus.playing);
      final spec = LevelPlanner(gameId: c.$2.gameId, optionalMechanics: const []).run(GameModeId.online, t.seed, difficulty: 4);
      final gl = c.$2.build(spec);
      final watch = await t.spectate();
      expect(watch.spectating, isTrue);
      final results = <int, RoundResult>{};
      final turns = <int>{};
      Widget view(PlayContext ctx) => ctx.generated.puzzle is TrickLevel ? TrickView(ctx: ctx) : TableView(ctx: ctx);
      await tester.pumpWidget(MaterialApp(
        home: Row(children: [
          for (var i = 0; i < c.$4; i++) Expanded(child: view(_ctx(gl, t.link(i), (r) => results[i] = r))),
          Expanded(child: AbsorbPointer(child: view(_ctx(gl, watch, (_) {})))),
        ]),
      ));
      var ms = 0;
      while ((t.status != MatchStatus.done || results.length < c.$4) && ms < 3600 * 1000) {
        await tester.pump(const Duration(milliseconds: 250));
        ms += 250;
        if (t.turn >= 0) turns.add(t.turn);
      }
      expect(t.status, MatchStatus.done, reason: 'maç bitmedi (hamle ${t.moveCount})');
      // Kimse başkasının yerine oynamadı, izleyici hiç yazmadı.
      expect(t.rejected, isEmpty);
      expect(turns.length, greaterThanOrEqualTo(2), reason: 'sıra bildirildi');
      expect(t.matches.first.dropped, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
