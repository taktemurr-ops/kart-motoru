// EK6 kural tamamlama: Konken'de masadaki jokeri alma, Euchre'de tek başına
// oynama, Eşli 101. Kaynaklar dosya içindeki testlerde.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/core/rng.dart';

KCard c(int rank, int suit, [int deck = 0]) => makeCard(rank, suit, deck);
const j0 = kKonkenJoker, j1 = kKonkenJoker + 1;

void main() {
  group('Konken: masadaki jokeri gerçek kartla alma', () {
    const k = KonkenRules();

    // 0 açmış, masada 5♥ ★ 7♥ serisi; 0 kart çekmiş (oyun aşaması).
    TableState table(List<KCard> hand, List<List<KCard>> melds, {bool opened = true}) {
      final s = TableState(seats: 4, hands: [hand, [c(2, kClubs)], [c(3, kClubs)], [c(4, kClubs)]], piles: [
        [c(8, kSpades), c(9, kSpades)],
        [c(13, kClubs)],
        <KCard>[],
        for (final m in melds) List.of(m),
      ]);
      s.vars[0] = 1;
      if (opened) s.vars[1] = 1;
      return s;
    }

    test('jokerin karşılığı: seride yerindeki değer, kütte eksik renk', () {
      expect(KonkenRules.fitsJoker([c(5, kHearts), j0, c(7, kHearts)], 1, c(6, kHearts)), isTrue);
      expect(KonkenRules.fitsJoker([c(5, kHearts), j0, c(7, kHearts)], 1, c(6, kHearts, 1)), isTrue, reason: 'ikinci desteden aynı kart');
      expect(KonkenRules.fitsJoker([c(5, kHearts), j0, c(7, kHearts)], 1, c(6, kSpades)), isFalse);
      expect(KonkenRules.fitsJoker([c(5, kHearts), j0, c(7, kHearts)], 1, c(8, kHearts)), isFalse);
      // Uçtaki joker: 9-10-★ serisinde ★ vale; 8 jokerin yerine geçmez.
      expect(KonkenRules.fitsJoker([c(9, kClubs), c(10, kClubs), j0], 2, c(11, kClubs)), isTrue);
      expect(KonkenRules.fitsJoker([c(9, kClubs), c(10, kClubs), j0], 2, c(8, kClubs)), isFalse);
      // Q-K-★: ★ As (sonda 14).
      expect(KonkenRules.fitsJoker([c(12, kHearts), c(13, kHearts), j0], 2, c(1, kHearts)), isTrue);
      // Küt: 7♠ 7♥ 7♦ ★ → yalnız 7♣.
      final set = [c(7, kSpades), c(7, kHearts), c(7, kDiamonds), j0];
      expect(KonkenRules.fitsJoker(set, 3, c(7, kClubs)), isTrue);
      expect(KonkenRules.fitsJoker(set, 3, c(7, kSpades, 1)), isFalse);
      expect(KonkenRules.fitsJoker(set, 3, c(8, kClubs)), isFalse);
      expect(KonkenRules.fitsJoker(set, 0, c(7, kClubs)), isFalse, reason: 'joker olmayan yer');
    });

    test('açmış oyuncu değişir; joker aynı turda kullanılmak zorunda', () {
      final s = table([c(6, kHearts), c(9, kClubs), c(9, kDiamonds), c(2, kSpades)], [
        [c(5, kHearts), j0, c(7, kHearts)],
      ]);
      final swaps = k.legalActions(s).where((a) => a.kind == 6).toList();
      expect(swaps, [TAction(6, [c(6, kHearts)], 0)]);
      k.apply(s, swaps.first);
      expect(s.piles[3], [c(5, kHearts), c(6, kHearts), c(7, kHearts)]);
      expect(s.hands[0], contains(j0));
      expect(k.takenDiscard(s), j0);
      final l = k.legalActions(s);
      expect(l, isNotEmpty);
      expect(l.every((a) => a.cards.contains(j0)), isTrue, reason: 'yalnız jokeri kullanan hamleler');
      expect(l.any((a) => a.kind == 0), isFalse, reason: 'joker atılamaz');
      k.apply(s, l.firstWhere((a) => a.kind == 2 && a.cards.length == 3));
      expect(k.takenDiscard(s), isNull);
      expect(k.legalActions(s).any((a) => a.kind == 0), isTrue);
    });

    test('açmamış oyuncu, kullanılamayacak joker ve kural kapalıyken değişim yok', () {
      final melds = [
        [c(5, kHearts), j0, c(7, kHearts)],
      ];
      expect(k.legalActions(table([c(6, kHearts), c(9, kClubs), c(9, kDiamonds)], melds, opened: false)).where((a) => a.kind == 6), isEmpty);
      // Küt dörde tamamlanınca joker başka yere işlenemiyor ve elde per yok.
      final full = [
        [c(7, kSpades), c(7, kHearts), c(7, kDiamonds), j0],
      ];
      expect(k.legalActions(table([c(7, kClubs), c(2, kSpades), c(4, kClubs)], full)).where((a) => a.kind == 6), isEmpty);
      // Seriye geri işlenebiliyorsa (4 ya da 8) değişim geçerli.
      expect(k.legalActions(table([c(6, kHearts), c(2, kSpades), c(4, kClubs)], melds)).where((a) => a.kind == 6), isNotEmpty);
      const off = KonkenRules(jokerSwap: false);
      expect(off.legalActions(table([c(6, kHearts), c(9, kClubs), c(9, kDiamonds)], melds)).where((a) => a.kind == 6), isEmpty);
    });

    test('alınan joker masadaki başka pere de işlenebilir', () {
      final s = table([c(7, kClubs), c(2, kSpades)], [
        [c(7, kSpades), c(7, kHearts), c(7, kDiamonds), j0],
        [c(3, kDiamonds), c(4, kDiamonds), c(5, kDiamonds)],
      ]);
      final swap = k.legalActions(s).firstWhere((a) => a.kind == 6);
      k.apply(s, swap);
      expect(s.piles[3].where(isJokerCard), isEmpty);
      final lay = k.legalActions(s);
      expect(lay.every((a) => a.kind == 3 && a.cards.first == j0), isTrue);
      k.apply(s, lay.first);
      expect(s.hands[0], [c(2, kSpades)]);
    });

    test('bot-bot: dört jokerli 200 el biter, değişim gerçekten oynanır', () {
      const r4 = KonkenRules(jokers: 4);
      var swaps = 0, done = 0;
      for (var g = 0; g < 200; g++) {
        final r = SeededRandom(9100 + g);
        final d = r4.deck();
        shuffleCards(d, r);
        final s = r4.deal(d, g % 4);
        var guard = 0;
        while (!s.over && guard++ < 4000) {
          final a = r4.quick(s, r);
          expect(r4.legalActions(s), contains(a));
          if (a.kind == 6) swaps++;
          r4.apply(s, a);
        }
        if (s.over) done++;
        final back = TableState.fromJson(s.serialize());
        expect(back.serialize(), s.serialize());
      }
      expect(done, 200);
      expect(swaps, greaterThan(0));
      // ignore: avoid_print
      print('konken bot-bot: 200 el, $swaps joker değişimi');
    });
  });

  group('Euchre: tek başına oynama (pagat.com/euchre/euchre.html)', () {
    const r = EuchreRules();

    test('teklifler: her koz söyleyişinin tek başına biçimi de var', () {
      final s = r.deal(r.deck(), 3);
      final up = suitOf(s.kitty.first);
      expect(r.legalBids(s, 0).toSet(), {0, 100 + up, EuchreRules.aloneBase + up});
      expect(const EuchreRules(allowAlone: false).legalBids(s, 0).toSet(), {0, 100 + up});
      expect(r.bidLabel(EuchreRules.aloneBase + up, 'tr'), contains('Tek başına'));
    });

    test('eşi oynamaz, ilk eli tek oynayanın solu açar, el üç kart', () {
      final s = r.deal(r.deck(), 3); // dağıtan 3
      final up = s.kitty.first;
      r.applyBid(s, 0, EuchreRules.aloneBase + suitOf(up));
      expect(s.hands[2], isEmpty, reason: 'eşin kartları kapandı');
      expect(s.turn, 3, reason: 'dağıtan açık kartı alıp atar');
      r.applyBid(s, 3, r.aiBid(s, 3, SeededRandom(1)));
      // Savunanlar (önce kozcunun solu) tek başına savunmayı geçer.
      expect(r.biddingOver(s), isFalse);
      expect(s.turn, 1);
      expect(r.legalBids(s, 1), [0, EuchreRules.defendAlone]);
      r.applyBid(s, 1, 0);
      expect(s.turn, 3);
      r.applyBid(s, 3, 0);
      expect(r.biddingOver(s), isTrue);
      r.finishBidding(s);
      expect(r.alone(s), isTrue);
      expect(r.sitsOut(s, 2), isTrue);
      expect(s.leader, 1);
      expect(r.trickSize(s), 3);
      expect(r.nextSeat(s, 1), 3);
      expect(r.nextSeat(s, 3), 0);
      expect(r.nextSeat(s, 0), 1);
      // Bir el: 1, 3, 0 oynar; kazanan sonraki eli açar.
      for (var i = 0; i < 3; i++) {
        final seat = s.turn;
        expect(seat, isNot(2));
        r.play(s, seat, r.legalPlays(s, seat).first);
      }
      expect(s.winners.length, 1);
      expect(s.trick, isEmpty);
      expect(s.leader, isNot(2));
    });

    test('dağıtanın eşi ilk turda tek başına söylerse dağıtan açık kartı almaz', () {
      final s = r.deal(r.deck(), 2); // dağıtan 2, eşi 0
      final up = s.kitty.first;
      r.applyBid(s, 0, EuchreRules.aloneBase + suitOf(up));
      expect(s.hands[2], isEmpty);
      expect(s.kitty.first, up);
      expect(s.turn, 1, reason: 'dağıtan atmaz; savunma kararı');
      r.applyBid(s, 1, 0);
      r.applyBid(s, 3, 0);
      expect(r.biddingOver(s), isTrue);
    });

    test('savunmada tek başına: kozcu tek başına iken; eşi oynamaz, savunan açar, kozcu batarsa 4 puan', () {
      final s = r.deal(r.deck(), 3);
      final up = s.kitty.first;
      r.applyBid(s, 0, EuchreRules.aloneBase + suitOf(up));
      r.applyBid(s, 3, r.aiBid(s, 3, SeededRandom(1))); // dağıtan atar
      expect(s.turn, 1);
      r.applyBid(s, 1, 0);
      r.applyBid(s, 3, EuchreRules.defendAlone);
      expect(r.loneDefender(s), 3);
      expect(s.hands[1], isEmpty, reason: 'savunanın eşi oynamaz');
      expect(r.biddingOver(s), isTrue);
      r.finishBidding(s);
      expect(s.leader, 3, reason: 'iki kişi tek başına: savunan açar');
      expect(r.trickSize(s), 2);
      expect(r.nextSeat(s, 3), 0);
      expect(r.nextSeat(s, 0), 3);
      final d = TrickState(seats: 4, hands: List.generate(4, (_) => <KCard>[]), kitty: [], dealer: 3)
        ..declarer = 0
        ..trump = kHearts
        ..contract = 1
        ..extra = 13;
      d.tricks[0] = 2;
      d.tricks[3] = 3;
      expect(r.handScores(d), [0, 4, 0, 4]);
      d.tricks[0] = 3;
      d.tricks[3] = 2;
      expect(r.handScores(d), [1, 0, 1, 0]);
    });

    test('bot: kozda güçlü savunan tek başına savunur, zayıfı geçer', () {
      final s = r.deal(r.deck(), 3);
      final t = suitOf(s.kitty.first);
      r.applyBid(s, 0, EuchreRules.aloneBase + t);
      r.applyBid(s, 3, r.aiBid(s, 3, SeededRandom(1)));
      s.hands[1]
        ..clear()
        ..addAll([c(11, t), c(11, sameColorSuit(t)), c(1, t), c(13, t), c(12, t)]);
      expect(r.aiBid(s, 1, SeededRandom(2)), EuchreRules.defendAlone);
      s.hands[1]
        ..clear()
        ..addAll([c(9, (t + 1) % 4), c(10, (t + 1) % 4), c(9, (t + 2) % 4), c(10, (t + 2) % 4), c(9, t)]);
      expect(r.aiBid(s, 1, SeededRandom(2)), 0);
    });

    test('kozcu tek başına değilse savunma kararı sorulmaz; kural kapalıysa da', () {
      final s = r.deal(r.deck(), 3);
      r.applyBid(s, 0, 100 + suitOf(s.kitty.first));
      r.applyBid(s, 3, r.aiBid(s, 3, SeededRandom(1)));
      expect(r.biddingOver(s), isTrue);
      const off = EuchreRules(allowDefendAlone: false);
      final t = off.deal(off.deck(), 2);
      off.applyBid(t, 0, EuchreRules.aloneBase + suitOf(t.kitty.first));
      expect(off.biddingOver(t), isTrue);
    });

    test('puan: tek başına beş el 4, üç-dört el 1, alamazsa karşıya 2', () {
      TrickState done(int makersTricks, {bool lone = true}) {
        final s = TrickState(seats: 4, hands: List.generate(4, (_) => <KCard>[]), kitty: [], dealer: 3)
          ..declarer = 0
          ..trump = kHearts
          ..contract = lone ? 1 : 0;
        s.tricks[0] = makersTricks;
        s.tricks[1] = 5 - makersTricks;
        return s;
      }

      expect(r.handScores(done(5)), [4, 0, 4, 0]);
      expect(r.handScores(done(4)), [1, 0, 1, 0]);
      expect(r.handScores(done(3)), [1, 0, 1, 0]);
      expect(r.handScores(done(2)), [0, 2, 0, 2]);
      expect(r.handScores(done(5, lone: false)), [2, 0, 2, 0]);
    });

    test('çok güçlü elle bot tek başına söyler', () {
      final s = r.deal(r.deck(), 3);
      final t = suitOf(s.kitty.first);
      s.hands[0]
        ..clear()
        ..addAll([c(11, t), c(11, sameColorSuit(t)), c(1, t), c(13, t), c(1, (t + 1) % 4 == sameColorSuit(t) ? (t + 2) % 4 : (t + 1) % 4)]);
      expect(r.aiBid(s, 0, SeededRandom(3)), EuchreRules.aloneBase + t);
    });

    test('bot-bot: 1500 el biter, tek başına eller de oynanır', () {
      final g = TrickGameRules(gameId: 'euchre', rulesFor: (_) => const EuchreRules());
      var lone = 0, defLone = 0;
      for (var i = 0; i < 1500; i++) {
        final lv = g.generate(const LevelPlanner(gameId: 'ek6', optionalMechanics: []).spec(i + 1));
        final end = TrickGameRules.simulate(lv, seat0Samples: 4);
        expect(end.phase, TrickPhase.over, reason: 'el $i');
        if (r.loneDefender(end) >= 0) {
          defLone++;
          expect(end.played.length, 10, reason: 'iki oyuncu × beş el');
        } else if (r.alone(end)) {
          lone++;
          expect(end.played.length, 15, reason: 'üç oyuncu × beş el');
          expect(end.tricks[end.partnerOf(end.declarer)], 0);
        } else if (end.played.isNotEmpty) {
          expect(end.played.length, 20);
        }
        final back = TrickState.fromJson(jsonDecode(end.serialize()) as Map<String, dynamic>);
        expect(back.serialize(), end.serialize());
      }
      expect(lone, greaterThan(0));
      // ignore: avoid_print
      print('euchre bot-bot: 1500 el, $lone tek başına, $defLone tek başına savunma');
    });
  });

  group('Eşli 101 (okey-gg.pages.dev/101/scoring "Duo")', () {
    const r = Okey101Rules(partners: true);

    test('bitirenin eşi bu el ceza ve ödül yazmaz; takım puanı toplanır', () {
      const solo = Okey101Rules();
      var checked = 0;
      for (var g = 0; g < 60 && checked < 10; g++) {
        final rng = SeededRandom(700 + g);
        final d = r.deck();
        shuffleCards(d, rng);
        final s = r.deal(d, g % 4);
        var guard = 0;
        while (!s.over && guard++ < 3000) {
          final a = r.quick(s, rng);
          final p = s.turn;
          final ends = a.kind == 0 && s.hands[p].length == 1;
          if (ends) {
            final alone = s.copy();
            solo.apply(alone, a);
            r.apply(s, a);
            expect(s.over && alone.over, isTrue);
            final mate = (p + 2) % 4;
            expect(s.scores[p], alone.scores[p] - r.inPlayPenalty(s, mate), reason: 'bitiren takım');
            expect(s.scores[mate], s.scores[p]);
            final o = (p + 1) % 4;
            expect(s.scores[o], alone.scores[o] + alone.scores[(o + 2) % 4], reason: 'karşı takım cezaları toplanır');
            expect(s.scores[(o + 2) % 4], s.scores[o]);
            checked++;
            break;
          }
          r.apply(s, a);
        }
        expect(s.over, isTrue, reason: 'el $g');
      }
      expect(checked, greaterThan(3));
    });

    test('bot-bot: eşli 101 maçı (9 el) biter, takımlar karşılıklı', () {
      final plan = TableMatchPlan(r);
      expect(plan.partnerships, isTrue);
      for (final seed in [1, 2, 3]) {
        final m = MatchPlan.simulate(plan, seed);
        expect(m.totals(plan.sides).length, 2);
        expect(plan.outcome(m), isNotNull);
        expect(m.played, 9);
      }
    });
  });
}
