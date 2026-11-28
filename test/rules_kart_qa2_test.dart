// Bağımsız QA turu 2 (29.11): oyun yönü, Konken, Briç açık el, Batak ihalesi,
// Euchre açık kart, 31 üçlü, Spider/Tarot çizim kimlikleri.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/core/rng.dart';

KCard c(int rank, int suit, [int deck = 0]) => makeCard(rank, suit, deck);
const j0 = kKonkenJoker, j1 = kKonkenJoker + 1;

void main() {
  group('Oyun yönü', () {
    test('Türk/Arap masalarında sıradaki oyuncu sağda (saat yönünün tersi)', () {
      expect(tableSeatAlign(1, 0, 4, ccw: true), Alignment.centerRight);
      expect(tableSeatAlign(3, 0, 4, ccw: true), Alignment.centerLeft);
      expect(tableSeatAlign(2, 0, 4, ccw: true), Alignment.topCenter);
      expect(tableSeatAlign(1, 0, 3, ccw: true), Alignment.centerRight);
      expect(tableSeatAlign(1, 0, 4), Alignment.centerLeft);
      for (final r in <TrickRules>[const BatakRules(), const BatakRules(pairs: true), const KingRules(), const TarneebRules(), const BalootRules(), const HokmRules()]) {
        expect(r.counterClockwise, isTrue, reason: '$r');
      }
      for (final r in <TableRules>[const PistiRules(), const KonkenRules(), const OldMaidRules(), const CheatRules()]) {
        expect(r.counterClockwise, isTrue, reason: '$r');
      }
      expect(const HeartsRules().counterClockwise, isFalse);
      expect(const ContractBridgeRules().counterClockwise, isFalse);
    });
  });

  group('Konken', () {
    const k = KonkenRules();

    test('iki deste + iki joker, dört oyuncuya onar kart, açılış 40', () {
      expect(k.deck().length, 106);
      expect(k.deck().where(isJokerCard).length, 2);
      final s = k.deal(k.deck(), 0);
      expect(s.hands.map((h) => h.length), [10, 10, 10, 10]);
      expect(s.piles[1].length, 1);
      expect(s.piles[0].length, 106 - 41);
      expect(k.openMin, 40);
    });

    test('per değerleri: joker yerine geçtiği kartın değerini alır', () {
      expect(KonkenRules.meldValue([c(7, kSpades), c(7, kHearts), j0]), 21);
      expect(KonkenRules.meldValue([c(5, kHearts), j0, c(7, kHearts)]), 18);
      expect(KonkenRules.meldValue([c(12, kHearts), c(13, kHearts), c(1, kHearts)]), 31);
      expect(KonkenRules.meldValue([c(1, kHearts), c(2, kHearts), c(3, kHearts)]), 6);
      expect(KonkenRules.meldValue([c(13, kHearts), c(1, kHearts), c(2, kHearts)]), -1);
      expect(KonkenRules.meldValue([c(5, kHearts), j0, j1]), -1, reason: 'en az iki gerçek kart');
      expect(KonkenRules.meldValue([c(7, kSpades), c(7, kSpades, 1), c(7, kHearts)]), -1, reason: 'küt: aynı renk iki kez olmaz');
      expect(KonkenRules.meldValue([c(9, kClubs), c(10, kClubs), j0]), 29, reason: 'joker üst uca: 9-10-V');
    });

    test('ceza değerleri: As 11, resimli 10, joker 25', () {
      expect(k.penalty(c(1, kSpades)), 11);
      expect(k.penalty(c(12, kSpades)), 10);
      expect(k.penalty(c(7, kSpades)), 7);
      expect(k.penalty(j0), 25);
    });

    TableState table(List<List<KCard>> hands, List<KCard> stock, KCard discard) =>
        TableState(seats: 4, hands: hands, piles: [stock, [discard], <KCard>[]], turn: 0);

    test('açılış barajı: 40 altı açılamaz', () {
      final s = table([
        [c(2, kSpades), c(3, kSpades), c(4, kSpades), c(9, kHearts)],
        [c(2, kDiamonds)],
        [c(3, kDiamonds)],
        [c(4, kDiamonds)],
      ], [c(8, kClubs)], c(13, kClubs));
      k.apply(s, const TAction(1, [], 0));
      expect(k.legalActions(s).where((a) => a.kind == 5), isEmpty);
    });

    test('konken: hiç açmadan tek turda biten olunca diğerlerinin cezası iki kat', () {
      final s = table([
        [c(10, kSpades), c(11, kSpades), c(12, kSpades), c(13, kHearts), c(13, kDiamonds), c(13, kClubs)],
        [c(2, kDiamonds)],
        [j0],
        [c(1, kHearts)],
      ], [c(5, kClubs)], c(9, kClubs));
      k.apply(s, const TAction(1, [], 0));
      final open = k.legalActions(s).firstWhere((a) => a.kind == 5);
      expect(open.cards.length, 6);
      k.apply(s, open);
      expect(s.hands[0], [c(5, kClubs)]);
      k.apply(s, TAction(0, [c(5, kClubs)]));
      expect(s.over, isTrue);
      expect(s.vars[5], 1);
      expect(k.finalScores(s), [4 + 50 + 22, -4, -50, -22]);
      expect(k.matchPoints(s), [0, 4, 50, 22]);
    });

    test('açmış oyuncu atığı ancak kullanacaksa alır; işleme ve jokerle işleme', () {
      final s = table([
        [c(7, kHearts), c(8, kHearts), c(2, kClubs)],
        [c(2, kDiamonds)],
        [c(3, kDiamonds)],
        [c(4, kDiamonds)],
      ], [c(5, kClubs)], c(9, kHearts));
      s.vars[1] = 1;
      expect(k.legalActions(s), contains(const TAction(1, [], 1)));
      k.apply(s, const TAction(1, [], 1));
      final l = k.legalActions(s);
      expect(l.every((a) => a.cards.contains(c(9, kHearts)) && a.kind != 0), isTrue);
      k.apply(s, l.firstWhere((a) => a.kind == 2));
      expect(s.piles[3], [c(7, kHearts), c(8, kHearts), c(9, kHearts)]);
      s.hands[0].add(j0);
      expect(k.legalActions(s), contains(TAction(3, const [j0], 0)));
    });
  });

  group('Kontrat Briç: açık el ve ihale', () {
    const r = ContractBridgeRules();
    test('ihale sınırı yok: pasla başlayan masada 7 Kozsuz da söylenebilir', () {
      final s = r.deal(r.deck(), 3);
      expect(r.legalBids(s, 0), contains(35));
      expect(r.legalBids(s, 0).where((b) => b > 0 && b < 36).length, 35);
    });

    test('ilk karttan sonra ilan edenin eşinin eli açılır ve onu ilan eden oynar', () {
      final s = r.deal(r.deck(), 3);
      r.applyBid(s, 0, 1 + 2 * 5 + 3); // 3♠
      for (var i = 0; i < 3; i++) {
        r.applyBid(s, s.turn, 0);
      }
      expect(r.biddingOver(s), isTrue);
      r.finishBidding(s);
      expect(s.declarer, 0);
      expect(r.openHand(s, 2), isFalse, reason: 'ilk karttan önce kapalı');
      expect(r.controllerOf(s, 2), 0);
      expect(r.controllerOf(s, 1), 1);
      r.play(s, 1, r.legalPlays(s, 1).first);
      expect(r.openHand(s, 2), isTrue);
      expect(r.openHand(s, 1), isFalse);
    });
  });

  group('Batak: ihale tur tur döner', () {
    test('pas diyen çıkar, yükselten devam eder; son kalan ihaleyi alır', () {
      const r = BatakRules();
      final s = r.deal(buildDeck(), 3); // 0 başlar
      r.applyBid(s, 0, 5);
      r.applyBid(s, 1, 6);
      r.applyBid(s, 2, 0);
      r.applyBid(s, 3, 0);
      expect(r.biddingOver(s), isFalse);
      expect(s.turn, 0, reason: 'ihale yeniden 0\'a döner');
      expect(r.legalBids(s, 0).where((b) => b > 0).first, 7);
      r.applyBid(s, 0, 7);
      expect(r.biddingOver(s), isFalse);
      expect(s.turn, 1, reason: 'pas diyenler atlanır');
      r.applyBid(s, 1, 0);
      expect(r.biddingOver(s), isFalse); // koz seçimi
      expect(s.declarer, 0);
      expect(s.contract, 7);
      expect(s.turn, 0);
      expect(r.legalBids(s, 0), [100, 101, 102, 103]);
    });

    test('eşli batakta yapay zekâ eşinin ihalesini geçmez', () {
      const r = BatakRules(pairs: true);
      final s = r.deal(buildDeck(), 3);
      r.applyBid(s, 0, 5);
      r.applyBid(s, 1, 0);
      expect(r.aiBid(s, 2, SeededRandom(1)), 0);
    });
  });

  group('Euchre: açık kart', () {
    test('ilk turda koz söylenince dağıtan açık kartı alır ve bir kart atar', () {
      const r = EuchreRules();
      final s = r.deal(r.deck(), 3); // dağıtan 3, 0 başlar
      final up = s.kitty.first;
      r.applyBid(s, 0, 100 + suitOf(up));
      expect(r.biddingOver(s), isFalse);
      expect(s.turn, 3);
      expect(s.hands[3], contains(up));
      expect(s.hands[3].length, 6);
      expect(r.cardBidding(s), isTrue);
      expect(r.legalBids(s, 3).toSet(), s.hands[3].toSet());
      final d = r.aiBid(s, 3, SeededRandom(2));
      r.applyBid(s, 3, d);
      expect(s.hands[3].length, 5);
      expect(s.kitty.length, 4);
      expect(s.kitty, contains(d));
      expect(r.biddingOver(s), isTrue);
    });
  });

  group('31', () {
    test('üç aynı değer 30½: 30\'u geçer, 31\'e yetmez', () {
      final trips = [c(7, kSpades), c(7, kHearts), c(7, kDiamonds)];
      final thirty = [c(13, kSpades), c(12, kSpades), c(11, kSpades)];
      expect(ThirtyOneRules.rank2(trips), 61);
      expect(ThirtyOneRules.rank2(thirty), 60);
      expect(ThirtyOneRules.rank2([c(1, kSpades), c(13, kSpades), c(12, kSpades)]), 62);
    });

    test('dağıtımda 31 gelen hemen kazanır', () {
      const r = ThirtyOneRules();
      final top = [c(1, kSpades), c(2, kHearts), c(3, kHearts), c(13, kSpades), c(4, kHearts), c(5, kHearts), c(12, kSpades), c(6, kHearts), c(7, kHearts)];
      final deck = [for (final x in buildDeck()) if (!top.contains(x)) x, ...top.reversed];
      final s = r.deal(deck, 2);
      expect(ThirtyOneRules.handValue(s.hands[0]), 31);
      expect(s.over, isTrue);
      expect(r.utility(s, 0), greaterThan(0));
    });
  });

  test('tek renkli Spider kartları Tarot kartı sayılmaz (çizim)', () {
    for (final x in buildDeck(decks: 2, suits: const [0])) {
      expect(isTarotSpecial(x), isFalse, reason: 'kart $x');
      expect(isJokerCard(x), isFalse);
    }
    for (final x in buildTarotDeck()) {
      expect(isTarotSpecial(x), rankOf(x) != rankOf(x) || x >= kTarotKnight);
    }
  });

  test('Blöf: ilk bölümler üretilir (güçlü bot kolay botları yenebilir)', () {
    final rules = TableGameRules(gameId: 'oyun-blof', rulesFor: (_) => const CheatRules());
    final planner = LevelPlanner(gameId: rules.gameId, optionalMechanics: const []);
    for (final lv in [1, 2, 3, 5, 10]) {
      expect(rules.build(planner.spec(lv)).validation.ok, isTrue, reason: 'bölüm $lv');
    }
  });
}
