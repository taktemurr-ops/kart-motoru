// Okey ve 101 Okey kural testleri (bağımsız QA, 28.11).
// Kaynaklar: pagat.com/rummy/okey.html, pagat.com/rummy/okey101.html,
// okey-gg.pages.dev/101/rules (Türkiye'de yaygın 101 kuralları).
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/rng.dart';

// Renkler: 0 sarı, 1 mavi, 2 siyah, 3 kırmızı. [copy] 0/1 (her taştan iki).
int tl(int c, int n, [int copy = 0]) => copy * 52 + c * 13 + n - 1;
int mn(int c, int n) => c * 13 + n - 1;
const y = 0, b = 1, k = 2, r = 3;

TableState okeyState(List<List<int>> hands, {required int okeyKind, List<int>? stock, List<int>? discard, int turn = 0, int phase = 1}) {
  final s = TableState(seats: hands.length, hands: hands.map((h) => List.of(h)).toList(), piles: [stock ?? [], discard ?? [], [tl(k, 1)]], turn: turn);
  s.vars[0] = phase;
  s.vars[1] = okeyKind;
  return s;
}

TableState st101(List<List<int>> hands,
    {int okeyKind = 51, List<int>? stock, List<int>? discard, int turn = 0, int phase = 1, List<List<int>> melds = const [], List<int> owners = const []}) {
  final s = TableState(
    seats: 4,
    hands: hands.map((h) => List.of(h)).toList(),
    piles: [
      stock ?? [tl(y, 1, 1), tl(y, 2, 1), tl(y, 3, 1)],
      discard ?? [],
      [tl(r, 12)],
      [for (final m in melds) ...m],
      for (var i = 0; i < melds.length; i++) [Okey101Rules.kMeldOwner + (owners.length > i ? owners[i] : 1), ...melds[i]],
    ],
    turn: turn,
    vars: List.filled(16, 0),
  );
  s.vars[0] = phase;
  s.vars[1] = okeyKind; // varsayılan: kırmızı 13 okey
  return s;
}

int _key(int t) => isOkeyFalseJoker(t) ? 200 : t % 52;

/// Hamle yasal mı (aynı taşın iki kopyası eşdeğer sayılır).
bool isLegal(List<TAction> legal, TAction a) => legal.any((l) =>
    l.kind == a.kind &&
    l.target == a.target &&
    l.cards.length == a.cards.length &&
    [for (var i = 0; i < l.cards.length; i++) l.cards[i] < 0 ? l.cards[i] == a.cards[i] : _key(l.cards[i]) == _key(a.cards[i])].every((x) => x));

void main() {
  group('Okey (pagat)', () {
    test('okey göstergenin bir büyüğü, 13\'ten sonra 1; sahte okey okeyin yerine geçer', () {
      expect(okeyKindFrom(tl(y, 13)), mn(y, 1));
      expect(okeyKindFrom(tl(b, 5, 1)), mn(b, 6));
      expect(okeyMeaning(104, mn(b, 6)), mn(b, 6));
      expect(okeyMeaning(tl(b, 6, 1), mn(b, 6)), -1);
      expect(okeyMeaning(tl(b, 7), mn(b, 6)), mn(b, 7));
    });

    test('dağıtım: 106 taş, başlayan 15, diğerleri 14, gösterge sahte okey olamaz', () {
      for (var seed = 1; seed <= 30; seed++) {
        const rules = OkeyRules();
        final deck = rules.deck();
        expect(deck.length, 106);
        shuffleCards(deck, SeededRandom(seed));
        final s = rules.deal(deck, seed % 4);
        final starter = (seed % 4 + 1) % 4;
        for (var p = 0; p < 4; p++) {
          expect(s.hands[p].length, p == starter ? 15 : 14);
        }
        expect(s.turn, starter);
        expect(isOkeyFalseJoker(s.piles[2].single), isFalse);
        final all = [...s.piles[0], ...s.piles[2], for (final h in s.hands) ...h];
        expect(all.toSet().length, 106);
      }
    });

    test('seriler: 12-13-1 geçerli, 13-1-2 geçersiz; aynı renkten iki taş grup olmaz', () {
      expect(okeyAllGrouped([mn(y, 12), mn(y, 13), mn(y, 1)]), isTrue);
      expect(okeyAllGrouped([mn(k, 13), mn(k, 1), mn(k, 2)]), isFalse);
      expect(okeyAllGrouped([mn(r, 7), mn(r, 7), mn(b, 7)]), isFalse);
      expect(okeyAllGrouped([mn(r, 7), mn(y, 7), mn(b, 7), mn(k, 7)]), isTrue);
      expect(okeyAllGrouped([mn(r, 7), mn(y, 7), mn(b, 7), mn(k, 7), -1]), isFalse); // 5'li grup olmaz
      expect(okeyAllGrouped([mn(r, 11), -1, mn(r, 13), mn(r, 1)]), isTrue);
    });

    // 14 taşı perlere ayrılan el: sarı 1-2-3, mavi 4-5-6, siyah 7-8-9-10, kırmızı 10-11-12-13.
    final grouped = [tl(y, 1), tl(y, 2), tl(y, 3), tl(b, 4), tl(b, 5), tl(b, 6), tl(k, 7), tl(k, 8), tl(k, 9), tl(k, 10), tl(r, 10), tl(r, 11), tl(r, 12), tl(r, 13)];
    const kind = 2 * 13 + 1; // okey siyah 2

    test('bitirme: 15. taş atılır, diğerleri 2 puan kaybeder', () {
      const rules = OkeyRules();
      final s = okeyState([
        [...grouped, tl(y, 9)],
        [tl(b, 9)],
        [tl(b, 10)],
        [tl(b, 11)],
      ], okeyKind: kind);
      final fin = rules.legalActions(s).where((a) => a.kind == 9).toList();
      expect(fin.map((a) => a.cards.single), [tl(y, 9)]);
      rules.apply(s, fin.single);
      expect(s.over, isTrue);
      expect(s.vars[2], 1);
      expect(rules.matchPoints(s), [0, -2, -2, -2]);
    });

    test('okey atarak bitirmek ve çiftle bitirmek 4 puan; Katlamalı\'da ikisi birden 8', () {
      const rules = OkeyRules();
      final s = okeyState([
        [...grouped, tl(k, 2)],
        [tl(b, 9)],
        [tl(b, 10)],
        [tl(b, 11)],
      ], okeyKind: kind);
      rules.apply(s, TAction(9, [tl(k, 2)]));
      expect(rules.matchPoints(s), [0, -4, -4, -4]);

      // Yedi çift (biri okeyle) + atılacak okey.
      final pairs = [tl(y, 1), tl(y, 1, 1), tl(b, 4), tl(b, 4, 1), tl(k, 7), tl(k, 7, 1), tl(r, 9), tl(r, 9, 1), tl(y, 11), tl(y, 11, 1), tl(b, 13), tl(b, 13, 1), tl(r, 3), tl(k, 2, 1)];
      final s2 = okeyState([
        [...pairs, tl(k, 2)],
        [tl(b, 9)],
        [tl(b, 10)],
        [tl(b, 11)],
      ], okeyKind: kind);
      expect(okeyPairCount(rules.meanings(s2, pairs)), 7);
      const rules2 = OkeyRules();
      rules2.apply(s2, TAction(9, [tl(k, 2)]));
      expect(rules2.matchPoints(s2), [0, -4, -4, -4]);

      const dbl = OkeyRules(doubling: true);
      final s3 = okeyState([
        [...pairs, tl(k, 2)],
        [tl(b, 9)],
        [tl(b, 10)],
        [tl(b, 11)],
      ], okeyKind: kind);
      dbl.apply(s3, TAction(9, [tl(k, 2)]));
      expect(dbl.matchPoints(s3), [0, -8, -8, -8]);
    });

    test('yalnız önceki oyuncunun son attığı taş alınır; deste bitince el kazanansız biter', () {
      const rules = OkeyRules();
      final s = okeyState([
        [tl(y, 5)],
        [tl(b, 9)],
        [tl(b, 10)],
        [tl(b, 11)],
      ], okeyKind: kind, stock: [], discard: [tl(r, 4), tl(r, 6)], phase: 0);
      final l = rules.legalActions(s);
      expect(l, containsAll([const TAction(1, [], 0), const TAction(1, [], 1)]));
      rules.apply(s, const TAction(1, [], 1));
      expect(s.hands[0], contains(tl(r, 6)));
      expect(s.hands[0], isNot(contains(tl(r, 4))));
      final s2 = okeyState([
        [tl(y, 5)],
        [tl(b, 9)],
        [tl(b, 10)],
        [tl(b, 11)],
      ], okeyKind: kind, stock: [], phase: 0);
      rules.apply(s2, const TAction(1, [], 0));
      expect(s2.over, isTrue);
      expect(s2.vars[2], 0);
      expect(rules.matchPoints(s2), [0, 0, 0, 0]);
    });

    test('botlar: 120 el yasal hamle, taş korunumu, her el biter, okey atılmaz (bitirme dışında)', () {
      var finished = 0, okeyFin = 0, total = 0;
      for (final players in [4, 2]) {
        for (var seed = 1; seed <= 60; seed++) {
          final rules = OkeyRules(players: players, skill: 1 + seed % 10);
          final deck = rules.deck();
          final rnd = SeededRandom(seed * 7 + players);
          shuffleCards(deck, rnd);
          final s = rules.deal(deck, seed % players);
          var guard = 0;
          while (!s.over && guard++ < 600) {
            final legal = rules.legalActions(s);
            final a = rules.quick(s, rnd);
            expect(isLegal(legal, a), isTrue, reason: 'seed $seed yasadışı $a');
            if (a.kind == 0) {
              expect(okeyMeaning(a.cards.first, rules.kind(s)) < 0, isFalse, reason: 'okey atıldı (seed $seed)');
            }
            rules.apply(s, a);
            final all = [...s.piles[0], ...s.piles[1], ...s.piles[2], for (final h in s.hands) ...h];
            expect(all.length, 106);
            expect(all.toSet().length, 106);
          }
          expect(s.over, isTrue, reason: 'seed $seed bitmedi');
          total++;
          if (s.vars[2] > 0) {
            finished++;
            final w = s.vars[2] - 1;
            expect(s.hands[w].length, 14);
            final m = rules.meanings(s, s.hands[w]);
            expect(okeyAllGrouped(m) || okeyPairCount(m) >= 7, isTrue);
            if (s.scores[w] >= 4) okeyFin++;
          }
        }
      }
      // ignore: avoid_print
      print('okey: $total el, bitirilen $finished, 4 puanlık bitiş $okeyFin');
      expect(finished, greaterThan(total ~/ 10));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  group('101 Okey (pagat + Türkiye\'de yaygın kural)', () {
    const rules = Okey101Rules();

    test('dağıtım: başlayan 22, diğerleri 21, destede 20 taş', () {
      final deck = rules.deck();
      shuffleCards(deck, SeededRandom(5));
      final s = rules.deal(deck, 3);
      expect(s.turn, 0);
      expect([for (final h in s.hands) h.length], [22, 21, 21, 21]);
      expect(s.piles[0].length, 20);
    });

    test('per değeri: 3\'lü seri orta taşın üç katı, okey yerine geçtiği taş; 12-13-1 101\'de geçersiz', () {
      final s = st101([[], [], [], []]);
      expect(rules.groupValue(s, [tl(y, 9), tl(y, 10), tl(y, 11)]), 30);
      expect(rules.groupValue(s, [tl(y, 9), tl(r, 13), tl(y, 11)]), 30); // okey 10 yerine
      expect(rules.groupValue(s, [tl(b, 12), tl(b, 13), tl(b, 1)]), -1);
      expect(okeyGroupValue([mn(b, 12), mn(b, 13), mn(b, 1)]), 26); // Okey'de geçerli
      expect(rules.groupValue(s, [tl(b, 1), tl(b, 2), tl(b, 3)]), 6);
      expect(rules.groupValue(s, [tl(b, 7), tl(y, 7), tl(k, 7), tl(r, 7)]), 28);
      expect(rules.groupValue(s, [tl(b, 7), tl(b, 7, 1), tl(k, 7)]), -1);
    });

    // Sarı 9-12 (42) + 13'ler mavi/siyah/kırmızı (39) + mavi 2-6 (20) = 101; sarı 1 boşta.
    final h101 = [tl(y, 9), tl(y, 10), tl(y, 11), tl(y, 12), tl(b, 13), tl(k, 13), tl(r, 13, 1), tl(b, 2), tl(b, 3), tl(b, 4), tl(b, 5), tl(b, 6), tl(y, 1)];
    // Okey siyah 7 (göstergesi siyah 6): elde okey yok.
    const kind = 2 * 13 + 6;

    test('101 ile açılır, 99 ile açılamaz', () {
      final s = st101([h101, [], [], []], okeyKind: kind);
      final open = rules.legalActions(s).where((a) => a.kind == 5).toList();
      expect(open.length, 1);
      final groups = rules.openGroups(open.single);
      expect(groups.fold<int>(0, (a, g) => a + rules.groupValue(s, g)), 101);
      // 99: mavi 2-6 yerine 6'lar (18).
      final h99 = [tl(y, 9), tl(y, 10), tl(y, 11), tl(y, 12), tl(b, 13), tl(k, 13), tl(r, 13, 1), tl(b, 6), tl(k, 6), tl(r, 6), tl(y, 1)];
      final s2 = st101([h99, [], [], []], okeyKind: kind);
      expect(rules.legalActions(s2).where((a) => a.kind == 5), isEmpty);
    });

    test('beş çiftle açılır, dört çiftle açılamaz; çiftle açan seri/grup açamaz ama işleyebilir', () {
      final p5 = [tl(y, 1), tl(y, 1, 1), tl(b, 4), tl(b, 4, 1), tl(k, 9), tl(k, 9, 1), tl(r, 3), tl(r, 3, 1), tl(y, 11), tl(y, 11, 1), tl(b, 8), tl(k, 12)];
      final s = st101([p5, [], [], []], okeyKind: kind);
      expect(rules.legalActions(s).where((a) => a.kind == 6).length, 1);
      final s2 = st101([p5.sublist(2), [], [], []], okeyKind: kind);
      expect(rules.legalActions(s2).where((a) => a.kind == 6), isEmpty);
      // Çiftle açmış oyuncu: elde 5-6-7 mavi var ama seri açamaz; masadaki
      // sarı 3-4-5'e 6 işleyebilir.
      final s3 = st101([
        [tl(b, 5), tl(b, 6), tl(b, 7), tl(y, 6), tl(k, 1)],
        [],
        [],
        [],
      ], okeyKind: kind, melds: [
        [tl(y, 3), tl(y, 4), tl(y, 5)]
      ]);
      s3.vars[2] = 1;
      s3.vars[3] = 1;
      final l = rules.legalActions(s3);
      expect(l.where((a) => a.kind == 2), isEmpty);
      expect(l.where((a) => a.kind == 3 && a.cards.single == tl(y, 6)).length, 1);
    });

    test('açmamış oyuncu atık taşı yalnız aynı el onunla açacaksa alır ve kullanmak zorundadır', () {
      // Mavi 6 olmadan 95; soldaki mavi 6 attı.
      final hand = [...h101]..remove(tl(b, 6));
      final s = st101([hand, [], [], []], okeyKind: kind, discard: [tl(b, 6)], phase: 0);
      expect(rules.canTake(s, 0), isTrue);
      rules.apply(s, const TAction(1, [], 1));
      expect(rules.mustUse(s), tl(b, 6));
      final l = rules.legalActions(s);
      expect(l, isNotEmpty);
      for (final a in l) {
        expect(a.kind == 5 || a.kind == 6, isTrue, reason: 'alınan taş kullanılmadan $a');
        expect(a.cards, contains(tl(b, 6)));
      }
      rules.apply(s, l.firstWhere((a) => a.kind == 5));
      expect(rules.opened(s, 0), isTrue);
      expect(rules.mustUse(s), -1);
      // İşe yaramayan atık alınamaz.
      final s2 = st101([hand, [], [], []], okeyKind: kind, discard: [tl(r, 9)], phase: 0);
      expect(rules.canTake(s2, 0), isFalse);
      expect(rules.legalActions(s2), [const TAction(1, [], 0)]);
    });

    test('açmış oyuncu atığı ancak per açacak ya da işleyecekse alır', () {
      final s = st101([
        [tl(k, 3), tl(k, 4), tl(y, 9), tl(b, 11)],
        [],
        [],
        [],
      ], okeyKind: kind, discard: [tl(k, 5)], phase: 0);
      s.vars[2] = 1;
      expect(rules.canTake(s, 0), isTrue);
      final s2 = st101([
        [tl(k, 3), tl(k, 9), tl(y, 9), tl(b, 11)],
        [],
        [],
        [],
      ], okeyKind: kind, discard: [tl(r, 5)], phase: 0);
      s2.vars[2] = 1;
      expect(rules.canTake(s2, 0), isFalse);
    });

    test('ceza: okey atmak ve işlek taş atmak 101 (açmamışken de); bitiren son taş cezasız', () {
      final s = st101([
        [tl(y, 6), tl(r, 13), tl(k, 1)],
        [tl(b, 1)],
        [tl(b, 2)],
        [tl(b, 3)],
      ], melds: [
        [tl(y, 3), tl(y, 4), tl(y, 5)]
      ]);
      expect(rules.discardPenalty(s, tl(y, 6)), isTrue);
      rules.apply(s, TAction(0, [tl(y, 6)]));
      expect(rules.inPlayPenalty(s, 0), 101);
      // Sıra yeniden 0'da: okey atmak.
      s
        ..turn = 0
        ..vars[0] = 1;
      expect(rules.discardPenalty(s, tl(r, 13)), isTrue);
      rules.apply(s, TAction(0, [tl(r, 13)]));
      expect(rules.inPlayPenalty(s, 0), 202);
      // Son taş: bitirir, ceza yazılmaz.
      s
        ..turn = 0
        ..vars[0] = 1
        ..vars[2] = 0x3;
      expect(rules.discardPenalty(s, tl(k, 1)), isFalse);
    });

    // El sonu çizelgesi (pagat). Koltuk 1 açmış (elde mavi 5 + siyah 9 + okey),
    // koltuk 2 çiftle açmış (kırmızı 2 + 3), koltuk 3 açmamış.
    TableState endState({required int last, bool pairWinner = false, bool elden = false, bool othersOpened = true}) {
      final s = st101([
        [last],
        [tl(b, 5), tl(k, 9), tl(r, 13)],
        [tl(r, 2), tl(r, 3)],
        [tl(y, 4), tl(y, 7)],
      ]);
      s.vars[2] = othersOpened ? 0x7 : 0x1;
      s.vars[3] = (pairWinner ? 1 : 0) | (othersOpened ? 4 : 0);
      if (elden) s.vars[9] = 1;
      return s;
    }

    test('el sonu: normal bitiş', () {
      final s = endState(last: tl(y, 7, 1));
      rules.apply(s, TAction(0, [tl(y, 7, 1)]));
      expect(s.over, isTrue);
      expect(rules.matchPoints(s), [-101, 14 + 101, 5 * 2, 202]);
    });

    test('el sonu: okey atarak bitiş iki kat (açmayan 404)', () {
      final s = endState(last: tl(r, 13, 1));
      rules.apply(s, TAction(0, [tl(r, 13, 1)]));
      expect(rules.matchPoints(s), [-202, 14 * 2 + 101, 5 * 2 * 2, 404]);
    });

    test('el sonu: çiftle bitiş iki kat, çift + okey dört kat (açmayana en çok 404)', () {
      final s = endState(last: tl(y, 7, 1), pairWinner: true);
      rules.apply(s, TAction(0, [tl(y, 7, 1)]));
      expect(rules.matchPoints(s), [-202, 14 * 2 + 101, 5 * 4, 404]);
      final s2 = endState(last: tl(r, 13, 1), pairWinner: true);
      rules.apply(s2, TAction(0, [tl(r, 13, 1)]));
      expect(rules.matchPoints(s2), [-404, 14 * 4 + 101, 5 * 8, 404]);
    });

    test('el sonu: elden bitme -202 / 404 (okeyle -404 / 808); başkası açmışsa elden sayılmaz', () {
      final s = endState(last: tl(y, 7, 1), elden: true, othersOpened: false);
      rules.apply(s, TAction(0, [tl(y, 7, 1)]));
      expect(rules.matchPoints(s), [-202, 404, 404, 404]);
      final s2 = endState(last: tl(r, 13, 1), elden: true, othersOpened: false);
      rules.apply(s2, TAction(0, [tl(r, 13, 1)]));
      expect(rules.matchPoints(s2), [-404, 808, 808, 808]);
      final s3 = endState(last: tl(y, 7, 1), elden: true);
      rules.apply(s3, TAction(0, [tl(y, 7, 1)]));
      expect(rules.matchPoints(s3), [-101, 14 + 101, 10, 202]);
    });

    test('deste biterse (okey-gg): açan varsa açmayan 202, açan el toplamı (okey 101); kimse açmadıysa yazılmaz', () {
      final s = endState(last: tl(y, 7, 1));
      s
        ..vars[0] = 0
        ..piles[0].clear()
        ..vars[10 + 3] = 1;
      rules.apply(s, const TAction(1, [], 0));
      expect(s.over, isTrue);
      expect(s.hands.any((h) => h.isEmpty), isFalse);
      expect(rules.matchPoints(s), [7, 14 + 101, 5 * 2, 202 + 101]);
      final t = endState(last: tl(y, 7, 1), othersOpened: false);
      t
        ..vars[2] = 0
        ..vars[0] = 0
        ..piles[0].clear()
        ..vars[10 + 3] = 1;
      rules.apply(t, const TAction(1, [], 0));
      expect(rules.matchPoints(t), [0, 0, 0, 101]);
    });

    test('artan açılış: 120 ile açılmışsa sonraki en az 121; 6 çiftten sonra en az 7 çift', () {
      const rules = Okey101Rules(progressive: true);
      expect(const Okey101Rules().isProgressive, isFalse); // yaygın uygulama: sabit 101 / 5 çift
      final s = st101([h101, [], [], []], okeyKind: kind);
      s.vars[14] = 120;
      expect(rules.openNeed(s), 121);
      expect(rules.legalActions(s).where((a) => a.kind == 5), isEmpty);
      const flat = Okey101Rules(progressive: false);
      expect(flat.legalActions(s).where((a) => a.kind == 5).length, 1);
      // Açılış değeri kaydedilir.
      final s2 = st101([h101, [], [], []], okeyKind: kind);
      rules.apply(s2, rules.legalActions(s2).firstWhere((a) => a.kind == 5));
      expect(s2.vars[14], 101);
      expect(rules.openNeed(s2), 102);
      final p6 = [tl(y, 1), tl(y, 1, 1), tl(b, 4), tl(b, 4, 1), tl(k, 9), tl(k, 9, 1), tl(r, 3), tl(r, 3, 1), tl(y, 11), tl(y, 11, 1), tl(b, 8), tl(b, 8, 1), tl(k, 12)];
      final s3 = st101([p6, [], [], []], okeyKind: kind);
      s3.vars[15] = 6;
      expect(rules.legalActions(s3).where((a) => a.kind == 6), isEmpty);
      s3.vars[15] = 5;
      final o6 = rules.legalActions(s3).where((a) => a.kind == 6).toList();
      expect(o6.length, 1);
      rules.apply(s3, o6.single);
      expect(s3.vars[15], 6);
    });

    test('okeyi masadan alma: gerçek taş okeyin yerine, okey ele; okeyi açana 101 ceza; grupta dört renk şart', () {
      final s = st101([
        [tl(y, 4), tl(b, 9), tl(k, 11)],
        [],
        [],
        [],
      ], melds: [
        [tl(y, 3), tl(r, 13), tl(y, 5)],
        [tl(b, 7), tl(k, 7), tl(r, 13, 1)],
      ]);
      s.vars[2] = 0x3;
      final l = rules.legalActions(s).where((a) => a.kind == 4).toList();
      expect(l, [TAction(4, [tl(y, 4)], 0)]);
      rules.apply(s, l.single);
      expect(rules.melds(s)[0].toSet(), {tl(y, 3), tl(y, 4), tl(y, 5)});
      expect(s.hands[0], contains(tl(r, 13)));
      expect(rules.inPlayPenalty(s, 1), 101);
      // 3'lü grupta (mavi-siyah 7 + okey) sarı 7 ile okey alınamaz; 4'lüde alınır.
      final t = st101([
        [tl(y, 7), tl(b, 1)],
        [],
        [],
        [],
      ], melds: [
        [tl(b, 7), tl(k, 7), tl(r, 13)],
      ]);
      t.vars[2] = 0x3;
      expect(rules.legalActions(t).where((a) => a.kind == 4), isEmpty);
      final u = st101([
        [tl(y, 7), tl(b, 1)],
        [],
        [],
        [],
      ], melds: [
        [tl(b, 7), tl(k, 7), tl(r, 7), tl(r, 13)],
      ], owners: [0]);
      u.vars[2] = 0x3;
      final l2 = rules.legalActions(u).where((a) => a.kind == 4).toList();
      expect(l2.length, 1);
      rules.apply(u, l2.single);
      expect(rules.inPlayPenalty(u, 0), 0); // kendi okeyi
      expect(u.hands[0], contains(tl(r, 13)));
    });

    test('botlar: 120 el yasal hamle, taş korunumu, atık aynı el kullanılır, masadaki perler geçerli, usta bot ceza almaz', () {
      var opened = 0, finished = 0, hands = 0, took = 0, pairOpen = 0;
      for (var seed = 1; seed <= 120; seed++) {
        final skill = 1 + seed % 10;
        final rr = Okey101Rules(skill: skill);
        final deck = rr.deck();
        final rnd = SeededRandom(seed * 31);
        shuffleCards(deck, rnd);
        final s = rr.deal(deck, seed % 4);
        var guard = 0;
        var takenBy = -1, takenTile = -1;
        while (!s.over && guard++ < 800) {
          final legal = rr.legalActions(s);
          final a = rr.quick(s, rnd);
          expect(isLegal(legal, a), isTrue, reason: 'seed $seed yasadışı $a');
          final p = s.turn;
          if (a.kind == 1 && a.target == 1) {
            takenBy = p;
            takenTile = s.piles[1].last;
            took++;
          }
          if (a.kind == 0 && skill == 10 && legal.any((l) => l.kind == 0 && !rr.discardPenalty(s, l.cards.first))) {
            expect(rr.discardPenalty(s, a.cards.first), isFalse, reason: 'seed $seed usta bot cezalı attı');
          }
          if (a.kind == 0 && takenBy == p) {
            expect(s.hands[p], isNot(contains(takenTile)), reason: 'seed $seed atıktan alınan taş kullanılmadı');
            takenBy = -1;
          }
          rr.apply(s, a);
          final melds = rr.melds(s);
          final all = [...s.piles[0], ...s.piles[1], ...s.piles[2], for (final m in melds) ...m, for (final h in s.hands) ...h];
          expect(all.length, 106, reason: 'seed $seed');
          expect(all.toSet().length, 106, reason: 'seed $seed');
          for (var i = 0; i < melds.length; i++) {
            if (melds[i].length == 2) {
              final m = rr.meanings(s, melds[i]);
              expect(m[0] == m[1] || m.contains(-1), isTrue, reason: 'seed $seed geçersiz çift');
            } else {
              expect(rr.groupValue(s, melds[i]), greaterThan(0), reason: 'seed $seed geçersiz per ${melds[i]}');
            }
          }
        }
        expect(s.over, isTrue, reason: 'seed $seed bitmedi');
        hands++;
        for (var p = 0; p < 4; p++) {
          if (rr.opened(s, p)) opened++;
          if (rr.pairOpened(s, p)) pairOpen++;
        }
        if (s.hands.any((h) => h.isEmpty)) finished++;
        final pts = rr.matchPoints(s);
        for (final v in pts) {
          expect(v.abs(), lessThanOrEqualTo(808 + 101 * 12), reason: 'seed $seed absürt puan $pts');
        }
      }
      // ignore: avoid_print
      print('101: $hands el, açan $opened (çift $pairOpen), bitirilen $finished, atıktan alma $took');
      expect(opened, greaterThan(hands));
      expect(finished, greaterThan(0));
    }, timeout: const Timeout(Duration(minutes: 6)));
  });
}
