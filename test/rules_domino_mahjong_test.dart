// Domino ve Mahjong kural testleri (bağımsız QA, 28.11).
// Kaynaklar: pagat.com/tile/wdom/draw.html (çekmeli domino),
// pagat.com/tile/wdom/partner.html (eşli/blok domino), pagat.com/mj/mjong.html,
// Japon Riichi kuralları (EMA Riichi Competition Rules 2016) ve sanma.
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/rng.dart';

int mj(int k, [int c = 0]) => 2000 + k * 4 + c;

void main() {
  group('Domino', () {
    test('dağıtım: iki kişi 7, üç-dört kişi 5; 28 taş korunur; en büyük çifti olan başlar ve onu koyar', () {
      for (final players in [2, 3, 4]) {
        for (var seed = 1; seed <= 40; seed++) {
          final rules = DominoRules(players);
          final deck = rules.deck();
          expect(deck.length, 28);
          shuffleCards(deck, SeededRandom(seed));
          final s = rules.deal(deck, 0);
          for (final h in s.hands) {
            expect(h.length, players == 2 ? 7 : 5);
          }
          var best = -1, holder = -1;
          for (var p = 0; p < players; p++) {
            for (final t in s.hands[p]) {
              if (dominoA(t) == dominoB(t) && dominoA(t) > best) {
                best = dominoA(t);
                holder = p;
              }
            }
          }
          if (holder >= 0) {
            expect(s.turn, holder);
            final l = rules.legalActions(s);
            expect(l.length, 1, reason: 'ilk taş en büyük çift olmalı');
            expect(dominoA(l.single.cards.single), best);
            expect(dominoB(l.single.cards.single), best);
          } else {
            expect(s.turn, 1);
          }
        }
      }
    });

    test('uçlara uyan taş konur; uymazsa yığından çekilir; yığın boşsa pas; kilitlenince en az noktalı kazanır', () {
      const rules = DominoRules(2);
      final s = TableState(seats: 2, hands: [
        [dominoTile(3, 5), dominoTile(1, 1)],
        [dominoTile(0, 2), dominoTile(6, 6)],
      ], piles: [
        [dominoTile(4, 4)],
        [dominoTile(5, 2)]
      ]);
      s.vars[0] = 5;
      s.vars[1] = 2;
      final l = rules.legalActions(s);
      expect(l, [TAction(0, [dominoTile(3, 5)], 0)]);
      rules.apply(s, l.single);
      expect(s.vars[0], 3);
      expect(s.piles[1].length, 2);
      // Koltuk 1: 0-2 sağ uca (2) uyar.
      expect(rules.legalActions(s), [TAction(0, [dominoTile(0, 2)], 1)]);
      rules.apply(s, TAction(0, [dominoTile(0, 2)], 1));
      expect(s.vars[1], 0);
      // Koltuk 0: 1-1 uymaz → çek.
      expect(rules.legalActions(s), [const TAction(1)]);
      rules.apply(s, const TAction(1));
      expect(s.turn, 0);
      expect(rules.legalActions(s), [const TAction(2)]); // 4-4 de uymaz, yığın boş
      rules.apply(s, const TAction(2));
      expect(rules.legalActions(s), [const TAction(2)]); // 6-6 uymaz
      rules.apply(s, const TAction(2));
      expect(s.over, isTrue);
      // Koltuk 0: 1-1 + 4-4 = 10, koltuk 1: 6-6 = 12 → koltuk 0 kazanır, 12 puan.
      expect(s.scores, [12, 0]);
    });

    test('elini bitiren rakiplerin noktalarını kazanır', () {
      const rules = DominoRules(3);
      final s = TableState(seats: 3, hands: [
        [dominoTile(2, 6)],
        [dominoTile(1, 3), dominoTile(0, 0)],
        [dominoTile(5, 5)],
      ], piles: [
        [],
        [dominoTile(6, 4)]
      ]);
      s.vars[0] = 6;
      s.vars[1] = 4;
      rules.apply(s, TAction(0, [dominoTile(2, 6)], 0));
      expect(s.over, isTrue);
      expect(s.scores, [4 + 10, 0, 0]);
    });

    test('eşli domino: yığından çekilmez, ortaklar puanı paylaşır; çift dokuzlu 55 taş, 10\'ar dağıtılır', () {
      const rules = PartnerDominoRules();
      final s = TableState(seats: 4, hands: [
        [dominoTile(1, 1)],
        [dominoTile(2, 3)],
        [dominoTile(4, 4)],
        [dominoTile(0, 5)],
      ], piles: [
        [dominoTile(6, 6)],
        [dominoTile(6, 5)]
      ]);
      s.vars[0] = 6;
      s.vars[1] = 5;
      expect(rules.legalActions(s), [const TAction(2)]);
      s.turn = 3;
      rules.apply(s, TAction(0, [dominoTile(0, 5)], 1));
      expect(s.over, isTrue);
      // 1-3 takımı kazanır: rakiplerde 1-1 + 4-4 = 10.
      expect(s.scores, [0, 10, 0, 10]);
      const nine = PartnerDominoRules(nine: true);
      final deck = nine.deck();
      expect(deck.length, 55);
      shuffleCards(deck, SeededRandom(3));
      final s9 = nine.deal(deck, 0);
      expect([for (final h in s9.hands) h.length], [10, 10, 10, 10]);
      expect(s9.piles[0].length, 15);
    });

    test('botlar: 300 oyun yasal hamle, taş korunumu, her oyun biter, puan tutarlı', () {
      final rnd = SeededRandom(99);
      for (var g = 0; g < 300; g++) {
        final rules = switch (g % 5) { 0 => const DominoRules(2), 1 => const DominoRules(3), 2 => const DominoRules(4), 3 => const PartnerDominoRules(), _ => const PartnerDominoRules(nine: true) };
        final deck = rules.deck();
        shuffleCards(deck, rnd);
        final s = rules.deal(deck, g % rules.seats);
        final n = deck.length;
        var guard = 0;
        while (!s.over && guard++ < 500) {
          final l = rules.legalActions(s);
          final a = rules.quick(s, rnd);
          expect(l, contains(a), reason: 'oyun $g');
          rules.apply(s, a);
          final all = [...s.piles[0], for (final t in s.piles[1]) dominoBase(t), for (final h in s.hands) ...h];
          expect(all.toSet().length, n, reason: 'oyun $g');
          // Sıra uçları tutarlı: komşu taşların değen yarıları eşit.
          final line = s.piles[1];
          for (var i = 0; i + 1 < line.length; i++) {
            final right = dominoIsFlipped(line[i]) ? dominoA(line[i]) : dominoB(line[i]);
            final left = dominoIsFlipped(line[i + 1]) ? dominoB(line[i + 1]) : dominoA(line[i + 1]);
            expect(right, left, reason: 'oyun $g sıra kırık');
          }
        }
        expect(s.over, isTrue, reason: 'oyun $g bitmedi');
        expect(s.scores.every((v) => v >= 0), isTrue);
      }
    });
  });

  group('Mahjong', () {
    test('takımlar: klasik/Riichi 136, Hong Kong 144 (çiçekli), sanma 108 (karakter 2-8 yok)', () {
      expect(const MahjongRules().deck().length, 136);
      expect(const MahjongRules(MahjongStyle.riichi).deck().length, 136);
      expect(const MahjongRules(MahjongStyle.hongKong).deck().length, 144);
      final sanma = const MahjongRules(MahjongStyle.sanma).deck();
      expect(sanma.length, 108);
      expect(sanma.where((t) => mjKind(t) >= 19 && mjKind(t) <= 25), isEmpty);
    });

    test('tamam el: 4 grup + çift; yedi çift; 13 farklı taş tamam değil', () {
      List<int> c(List<int> ks) {
        final x = List.filled(34, 0);
        for (final k in ks) {
          x[k]++;
        }
        return x;
      }

      // 123p 456p 789s 111m EE
      expect(mjComplete(c([0, 1, 2, 3, 4, 5, 15, 16, 17, 18, 18, 18, 27, 27]), 4), isTrue);
      expect(mjComplete(c([0, 1, 2, 3, 4, 5, 15, 16, 17, 18, 18, 19, 27, 27]), 4), isFalse);
      // 1112345678999p (dokuz kapı) + 5p
      expect(mjComplete(c([0, 0, 0, 1, 2, 3, 4, 4, 5, 6, 7, 8, 8, 8]), 4), isTrue);
      expect(mjSevenPairs(c([0, 0, 3, 3, 9, 9, 12, 12, 20, 20, 27, 27, 33, 33])), isTrue);
      expect(mjSevenPairs(c([0, 0, 0, 0, 9, 9, 12, 12, 20, 20, 27, 27, 33, 33])), isFalse); // dört aynı taş iki çift sayılmaz
      // Rüzgâr/ejderle sıralı olmaz.
      expect(mjComplete(c([27, 28, 29, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 9]), 4), isFalse);
      expect(mjShanten(c([0, 1, 2, 3, 4, 5, 15, 16, 17, 18, 18, 18, 27]), 4), 0);
    });

    test('Riichi ödeme çizelgesi (30 fu): çocuk 1000/2000/3900/7700, mangan 8000, yakuman 32000; doğu 1,5 katı', () {
      expect(MahjongRules.riichiPay(1, dealer: false), 1000);
      expect(MahjongRules.riichiPay(3, dealer: false), 3900);
      expect(MahjongRules.riichiPay(4, dealer: false), 7700);
      expect(MahjongRules.riichiPay(5, dealer: false), 8000);
      expect(MahjongRules.riichiPay(6, dealer: false), 12000);
      expect(MahjongRules.riichiPay(8, dealer: false), 16000);
      expect(MahjongRules.riichiPay(11, dealer: false), 24000);
      expect(MahjongRules.riichiPay(13, dealer: false), 32000);
      expect(MahjongRules.riichiPay(5, dealer: true), 12000);
      expect(MahjongRules.riichiPay(13, dealer: true), 48000);
    });

    test('pung/chow ile taş alan oyuncu o turda kazanamaz ve kong açamaz, önce atar', () {
      const rules = MahjongRules();
      // Koltuk 1: 2p 2p + 345s 678s 111m EE EE? → 2p'yi pung yapınca 11 taşla
      // "tamam" görünür; kural gereği önce bir taş atmalı.
      final hand1 = [mj(1), mj(1, 1), mj(11), mj(12), mj(13), mj(14), mj(15), mj(16), mj(18), mj(18, 1), mj(18, 2), mj(27), mj(27, 1)];
      final piles = <List<int>>[
        [for (var i = 0; i < 40; i++) mj(30 - i % 3, i % 4)],
        [mj(1, 2)],
        for (var p = 0; p < 12; p++) <int>[],
      ];
      final s = TableState(seats: 4, hands: [
        [mj(5)],
        hand1,
        [mj(6)],
        [mj(7)],
      ], piles: piles, vars: List.filled(12, 0), turn: 1);
      s.vars[0] = 3; // üçlü/dörtlü sorusu
      s.vars[1] = 0;
      s.vars[2] = 1;
      final l = rules.legalActions(s);
      expect(l, contains(TAction(3, [mj(1), mj(1, 1)])));
      rules.apply(s, TAction(3, [mj(1), mj(1, 1)]));
      expect(s.vars[0], 1);
      final after = rules.legalActions(s);
      expect(after.where((a) => a.kind == 9 || a.kind == 7 || a.kind == 8), isEmpty);
      expect(after.every((a) => a.kind == 0), isTrue);
      expect(rules.quick(s, SeededRandom(1)).kind, 0);
    });

    group('Riichi yaku ve ödeme', () {
      const rules = MahjongRules(MahjongStyle.riichi);
      TableState rs(List<int> kinds) {
        final used = <int, int>{};
        final hand = [
          for (final k in kinds) mj(k, used.update(k, (v) => v + 1, ifAbsent: () => 0)),
        ];
        final s = TableState(seats: 4, hands: [<int>[], hand, <int>[], <int>[]], piles: [
          [for (var i = 0; i < 40; i++) mj(30, 3)],
          <int>[],
          for (var p = 0; p < 12; p++) <int>[],
        ], vars: List.filled(15, 0));
        s.vars[3] = 33; // dora: elde olmayan beyaz ejder
        return s;
      }

      int ron(List<int> kinds, int winKind) {
        final s = rs(kinds);
        return rules.winValue(s, 1, mj(winKind, 3), selfDraw: false);
      }

      test('ittsu (kapalı 2)', () {
        expect(ron([0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 26], 26), 2);
      });
      test('sanshoku + tanyao (2 + 1)', () {
        expect(ron([1, 2, 3, 10, 11, 12, 19, 20, 21, 5, 6, 7, 13], 13), 3);
      });
      test('iipeikou + tanyao (1 + 1)', () {
        expect(ron([1, 1, 2, 2, 3, 3, 13, 14, 15, 23, 24, 25, 22], 22), 2);
      });
      test('chanta (kapalı 2) ve junchan (kapalı 3)', () {
        expect(ron([0, 1, 2, 15, 16, 17, 24, 25, 26, 9, 10, 11, 27], 27), 2);
        expect(ron([0, 1, 2, 15, 16, 17, 24, 25, 26, 9, 10, 11, 8], 8), 3);
      });
      test('yaku yoksa kazanılamaz', () {
        // 123p 456s 789m 111p? → 123p 456s 789m 222s + kuzey çifti: yaku yok (ron, kapalı, tanki).
        expect(ron([0, 1, 2, 12, 13, 14, 24, 25, 26, 10, 10, 10, 30], 30), -1);
      });
      test('fu: pinfu ron 30 / tsumo 20, kapalı ron + doğu üçlüsü + kanchan 40, yedi çift 25', () {
        final pin = rs([1, 2, 3, 4, 5, 6, 11, 12, 13, 23, 24, 25, 10, 10]);
        expect(rules.riichiFu(pin, 1, pin.hands[1].firstWhere((t) => mjKind(t) == 4), selfDraw: false), 30);
        expect(rules.riichiFu(pin, 1, pin.hands[1].firstWhere((t) => mjKind(t) == 4), selfDraw: true), 20);
        final kan = rs([27, 27, 27, 1, 2, 3, 12, 13, 14, 23, 24, 25, 26, 26]);
        expect(rules.riichiFu(kan, 1, kan.hands[1].firstWhere((t) => mjKind(t) == 2), selfDraw: false), 40);
        final sp = rs([0, 0, 3, 3, 9, 9, 12, 12, 20, 20, 27, 27, 33, 33]);
        expect(rules.riichiFu(sp, 1, sp.hands[1].first, selfDraw: false), 25);
      });
      test('fu ile ödeme: 1 han 40 fu çocuk ron 1300; 3 han 70 fu ve 4 han 40 fu mangan', () {
        expect(MahjongRules.riichiPay(1, dealer: false, fu: 40), 1300);
        expect(MahjongRules.riichiPay(3, dealer: false, fu: 70), 8000);
        expect(MahjongRules.riichiPay(4, dealer: false, fu: 40), 8000);
        expect(MahjongRules.riichiPay(2, dealer: true, fu: 25), 2400);
        final s = rs([0]);
        s.over = true;
        s.vars[5] = 2;
        s.vars[8] = 0;
        s.vars[12] = 40;
        s.scores.setAll(0, [-3, 3, 0, 0]);
        expect(rules.matchPoints(s), [-1300, 1300, 0, 0]);
      });
      test('kokushi musou yakuman; ippatsu ve rinshan birer han', () {
        expect(ron([0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33], 33), 13);
        final base = [1, 2, 3, 4, 5, 6, 11, 12, 13, 23, 24, 25, 10];
        final a = rs(base);
        a.vars[4] = 1 << 1; // riichi
        final v1 = rules.winValue(a, 1, mj(10, 3), selfDraw: false);
        a.vars[13] = 1 << 1; // ippatsu
        expect(rules.winValue(a, 1, mj(10, 3), selfDraw: false), v1 + 1);
        final b = rs([...base, 10]);
        final v2 = rules.winValue(b, 1, null, selfDraw: true);
        b.vars[14] = 1; // kong sonrası çekiş
        expect(rules.winValue(b, 1, null, selfDraw: true), v2 + 1);
      });
      test('kendi çekiş ödemesi: çocukta doğu yarı, diğerleri çeyrek; doğuda herkes üçte bir', () {
        final s = rs([0]);
        s.over = true;
        s.vars[5] = 2;
        s.vars[8] = 1;
        s.scores[1] = 3; // 1 han
        expect(rules.matchPoints(s), [-500, 1100, -300, -300]);
        final d = rs([0]);
        d.over = true;
        d.vars[5] = 1;
        d.vars[8] = 1;
        d.scores[0] = 3;
        expect(rules.matchPoints(d), [1500, -500, -500, -500]);
      });
    });

    test('sanma: 1 karakter göstergesinin dorası 9 karakter', () {
      const rules = MahjongRules(MahjongStyle.sanma);
      for (var seed = 1; seed < 400; seed++) {
        final deck = rules.deck();
        shuffleCards(deck, SeededRandom(seed));
        if (mjKind(deck.first) != 18) continue;
        final s = rules.deal(deck, 0);
        expect(s.vars[3], 26);
        return;
      }
    });

    for (final style in MahjongStyle.values) {
      test('botlar ($style): 40 el yasal hamle, taş korunumu, biter, kazananın eli tamam', () {
        var wins = 0;
        for (var seed = 1; seed <= 40; seed++) {
          final rules = MahjongRules(style, 0, seed % 3);
          final deck = rules.deck();
          final rnd = SeededRandom(seed * 13);
          shuffleCards(deck, rnd);
          final s = rules.deal(deck, seed % rules.seats);
          final n = deck.length;
          var guard = 0;
          while (!s.over && guard++ < 2000) {
            final l = rules.legalActions(s);
            final a = rules.quick(s, rnd);
            expect(l.any((x) => x.kind == a.kind && x.target == a.target && x.cards.length == a.cards.length && [for (var i = 0; i < x.cards.length; i++) mjKind(x.cards[i]) == mjKind(a.cards[i])].every((b) => b)), isTrue,
                reason: '$style seed $seed yasadışı $a');
            rules.apply(s, a);
            final all = [s.piles[0], s.piles[1], for (var p = 0; p < rules.seats; p++) s.piles[rules.exposedBase + p], for (final h in s.hands) h].expand((x) => x).toList();
            expect(all.length, n, reason: '$style seed $seed');
            expect(all.toSet().length, n, reason: '$style seed $seed');
          }
          expect(s.over, isTrue, reason: '$style seed $seed bitmedi');
          final w = s.vars[5] - 1;
          if (w >= 0) {
            wins++;
            final c = rules.counts(s.hands[w]);
            final need = 4 - rules.openSets(s, w);
            expect(mjComplete(List.of(c), need) || mjSevenPairs(c), isTrue, reason: '$style seed $seed');
            expect(rules.matchPoints(s).fold<int>(0, (a, b) => a + b), 0, reason: 'sıfır toplamlı olmalı');
          }
        }
        // ignore: avoid_print
        print('mahjong $style: 40 el, kazanılan $wins');
        expect(wins, greaterThan(2));
      }, timeout: const Timeout(Duration(minutes: 4)));
    }
  });
}
