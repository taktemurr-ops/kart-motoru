// Bağımsız QA turu (28.11): kural kitabına karşı yazılmış kural testleri.
// Kaynaklar: pagat.com (Rıfkı/King, Pişti, Hearts, Spades, Contract Bridge,
// Rummy, Gin Rummy, Thirty-One, Old Maid), Türkiye'de yaygın İhaleli Batak.
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/level_plan.dart';

TrickState _play(TrickRules r, List<List<KCard>> hands, {int trump = -1, int contract = 0, int leader = 0}) {
  final s = TrickState(seats: hands.length, hands: hands, kitty: <KCard>[], dealer: 3, trump: trump);
  s
    ..phase = TrickPhase.play
    ..contract = contract
    ..leader = leader
    ..turn = leader;
  return s;
}

KCard c(int rank, int suit, [int deck = 0]) => makeCard(rank, suit, deck);

void main() {
  // ------------------------------------------------------------------ Batak
  group('Batak (İhaleli)', () {
    const r = BatakRules();

    test('ihale en az 5; sonraki ihale öncekinden büyük olmalı', () {
      final s = r.deal(buildDeck(), 3);
      expect(r.legalBids(s, s.turn), [0, 5, 6, 7, 8, 9, 10, 11, 12, 13]);
      r.applyBid(s, s.turn, 7);
      expect(r.legalBids(s, s.turn).where((b) => b > 0).first, 8);
    });

    test('herkes pas derse dağıtan en az ihaleyi alır, kozu seçer ve ilk eli açar', () {
      final s = r.deal(buildDeck(), 2);
      for (var i = 0; i < 4; i++) {
        r.applyBid(s, s.turn, BatakRules.pass);
        if (r.biddingOver(s)) r.finishBidding(s);
      }
      expect(s.declarer, 2);
      expect(s.contract, 5);
      expect(s.turn, 2);
      // Koz seçimi: dört renk.
      expect(r.legalBids(s, 2), [100, 101, 102, 103]);
      r.applyBid(s, 2, 101);
      expect(r.biddingOver(s), isTrue);
      r.finishBidding(s);
      expect(s.trump, kHearts);
      expect(s.phase, TrickPhase.play);
      expect(s.leader, 2);
      expect(s.turn, 2);
    });

    test('renk yoksa ve masada daha büyük koz varsa da koz atmak zorunlu', () {
      final s = _play(r, [
        [c(5, kClubs)],
        [c(12, kHearts), c(3, kSpades)],
        [c(4, kHearts), c(9, kDiamonds)],
        [c(9, kClubs)],
      ], trump: kHearts);
      s.extra = 1;
      r.play(s, 0, c(5, kClubs));
      r.play(s, 1, c(12, kHearts)); // sinek yok: kozla kesti
      // Sineği yok, kozu (4♥) kızı geçemez ama yine de koz atmak zorunda.
      expect(r.legalPlays(s, 2), [c(4, kHearts)]);
    });

    test('kozla kesilmiş ele renkle uyan yükseltmek zorunda değildir', () {
      final s = _play(r, [
        [c(5, kClubs)],
        [c(2, kHearts)],
        [c(3, kClubs), c(13, kClubs)],
        [c(9, kClubs)],
      ], trump: kHearts);
      s.extra = 1;
      r.play(s, 0, c(5, kClubs));
      r.play(s, 1, c(2, kHearts));
      expect(r.legalPlays(s, 2).toSet(), {c(3, kClubs), c(13, kClubs)});
    });

    test('puan: tutturan aldığı el kadar, batan ihale kadar eksi; diğerleri aldığı el', () {
      final s = r.deal(buildDeck(), 3);
      s
        ..phase = TrickPhase.over
        ..declarer = 1
        ..contract = 6;
      s.tricks.setAll(0, [2, 7, 3, 1]);
      expect(r.handScores(s), [2, 7, 3, 1]);
      s.tricks.setAll(0, [4, 5, 3, 1]);
      expect(r.handScores(s), [4, -6, 3, 1]);
    });

    test('eşli batak: eşlerin elleri toplanır', () {
      const p = BatakRules(pairs: true);
      final s = p.deal(buildDeck(), 3);
      s
        ..phase = TrickPhase.over
        ..declarer = 0
        ..contract = 8;
      s.tricks.setAll(0, [5, 2, 3, 3]);
      expect(p.handScores(s), [8, 5, 8, 5]);
      s.tricks.setAll(0, [4, 3, 3, 3]);
      expect(p.handScores(s), [-8, 6, -8, 6]);
    });

    test('koz maça: ihale yok, maça koz; söylediğini tutturan 10 × söz + fazla', () {
      const k = BatakRules(spadesTrump: true);
      final s = k.deal(buildDeck(), 3);
      for (var i = 0; i < 4; i++) {
        k.applyBid(s, s.turn, 3);
      }
      expect(k.biddingOver(s), isTrue);
      k.finishBidding(s);
      expect(s.trump, kSpades);
      s
        ..phase = TrickPhase.over
        ..tricks.setAll(0, [4, 2, 3, 4]);
      expect(k.handScores(s), [31, -30, 30, 31]);
    });
  });

  // ------------------------------------------------------------------ King
  group('King (Rıfkı)', () {
    const r = KingRules();

    test('erkek almaz: masada daha büyük kart varsa vale de verilmek zorunda', () {
      final s = _play(r, [
        [c(12, kClubs)],
        [c(11, kClubs), c(4, kClubs)],
        [c(2, kHearts)],
        [c(2, kDiamonds)],
      ], contract: 2);
      r.play(s, 0, c(12, kClubs));
      expect(r.legalPlays(s, 1), [c(11, kClubs)]);
    });

    test('kupa almaz: kupa atılmadan kupayla çıkılmaz (yalnız kupası yoksa)', () {
      final s = _play(r, [
        [c(2, kHearts), c(3, kClubs)],
        [c(4, kClubs)],
        [c(5, kClubs)],
        [c(6, kClubs)],
      ], contract: 1);
      expect(r.legalPlays(s, 0), [c(3, kClubs)]);
      final t = _play(r, [
        [c(2, kHearts), c(3, kHearts)],
        [c(4, kClubs), c(5, kClubs)],
        [c(5, kDiamonds), c(6, kDiamonds)],
        [c(6, kClubs), c(7, kClubs)],
      ], contract: 1);
      expect(r.legalPlays(t, 0).toSet(), {c(2, kHearts), c(3, kHearts)});
    });

    test('koz oyunu: renk yoksa koz atmak zorunlu (altına da olsa); kozla çıkış serbest', () {
      final s = _play(r, [
        [c(1, kClubs), c(2, kSpades)],
        [c(10, kSpades), c(3, kDiamonds)],
        [c(4, kSpades), c(5, kDiamonds)],
        [c(6, kClubs), c(7, kDiamonds)],
      ], trump: kSpades, contract: 6);
      expect(r.legalPlays(s, 0).toSet(), {c(1, kClubs), c(2, kSpades)});
      r.play(s, 0, c(1, kClubs));
      expect(r.legalPlays(s, 1), [c(10, kSpades)]);
    });

    test('puanlar pagat çizelgesi: el −50, kupa −30, erkek −60, kız −100, rıfkı −320, son iki −180, koz +50', () {
      final s = r.deal(buildDeck(), 3);
      s.phase = TrickPhase.over;
      for (final h in s.hands) {
        h.clear();
      }
      s.taken[0].addAll([c(2, kHearts), c(3, kHearts), c(13, kSpades), c(11, kClubs), c(12, kDiamonds), c(13, kHearts)]);
      s.tricks.setAll(0, [3, 4, 3, 3]);
      s.winners.addAll([0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3, 1]);
      s.contract = 0;
      expect(r.handScores(s)[0], -150);
      s.contract = 1;
      expect(r.handScores(s)[0], -90);
      s.contract = 2;
      expect(r.handScores(s)[0], -180);
      s.contract = 3;
      expect(r.handScores(s)[0], -100);
      s.contract = 5;
      expect(r.handScores(s)[0], -320);
      s.contract = 6;
      expect(r.handScores(s)[1], 200);
      s.contract = 4;
      expect(r.handScores(s), [0, -180, 0, -180]);
    });

    test('Rıfkı: kupa papazını almayan eli kazanmış sayılır (hedef)', () {
      final s = r.deal(buildDeck(), 3);
      s
        ..phase = TrickPhase.over
        ..contract = 5;
      s.taken[2].add(c(13, kHearts));
      expect(TrickGoal.win.check(r, s), isTrue);
      s.taken[2].clear();
      s.taken[0].add(c(13, kHearts));
      expect(TrickGoal.win.check(r, s), isFalse);
    });

    test('bölümlerde bütün sözleşmeler çıkar (Rıfkı ve Son İki dahil)', () {
      final rules = TrickGameRules(gameId: 'oyun-king', rulesFor: (_) => const KingRules());
      final planner = LevelPlanner(gameId: rules.gameId, optionalMechanics: const []);
      final seen = <int>{};
      for (var lv = 1; lv <= 40; lv++) {
        seen.add(rules.build(planner.spec(lv)).puzzle.start.contract);
      }
      expect(seen, containsAll([4, 5]), reason: 'görülen sözleşmeler: $seen');
    });

    test('ceza toplamları: kupa −390, erkek −480, kız −400, el −650', () {
      for (final (contract, total) in [(0, -650), (1, -390), (2, -480), (3, -400)]) {
        final s = r.deal(buildDeck(), 3);
        s
          ..phase = TrickPhase.over
          ..contract = contract;
        s.taken[1].addAll(buildDeck());
        s.tricks[1] = 13;
        expect(r.handScores(s).fold<int>(0, (a, b) => a + b), total, reason: 'sözleşme $contract');
      }
    });
  });

  // ------------------------------------------------------------------ Hearts
  group('Hearts', () {
    const r = HeartsRules(passDir: 3);

    test('ilk eli sinek ikilisi açar; ilk elde ceza kartı atılmaz', () {
      final s = r.deal(buildDeck(), 0);
      final opener = s.turn;
      expect(s.hands[opener], contains(c(2, kClubs)));
      expect(r.legalPlays(s, opener), [c(2, kClubs)]);
    });

    test('kupa kırılmadan kupayla çıkılmaz', () {
      final s = _play(r, [
        [c(5, kHearts), c(6, kDiamonds)],
        [c(2, kClubs)],
        [c(3, kClubs)],
        [c(4, kClubs)],
      ]);
      s.played.addAll([1, 2, 3, 4]);
      expect(r.legalPlays(s, 0), [c(6, kDiamonds)]);
    });

    test('ay vurma: 26 ceza alan 0, diğerleri 26', () {
      final s = r.deal(buildDeck(), 0);
      s.phase = TrickPhase.over;
      s.taken[2].addAll([for (var k = 1; k <= 13; k++) c(k, kHearts), c(12, kSpades)]);
      expect(r.handScores(s), [-26, -26, 0, -26]);
      expect(r.matchPoints(s), [26, 26, 0, 26]);
    });

    test('kart geçirme: sola üç kart', () {
      const left = HeartsRules(passDir: 0);
      final s = left.deal(buildDeck(), 0);
      final give = [for (var p = 0; p < 4; p++) s.hands[p].take(3).toList()];
      for (var p = 0; p < 4; p++) {
        for (final card in give[p]) {
          left.applyBid(s, p, card);
        }
      }
      expect(left.biddingOver(s), isTrue);
      left.finishBidding(s);
      for (var p = 0; p < 4; p++) {
        expect(s.hands[(p + 1) % 4], containsAll(give[p]));
        expect(s.hands[p].length, 13);
      }
    });
  });

  // ------------------------------------------------------------------ Spades
  group('Spades', () {
    const r = SpadesRules();

    test('sıfır (nil) söyleyenin elleri eşinin ihalesine sayılmaz', () {
      final s = r.deal(buildDeck(), 3);
      s.bids.setAll(0, [0, 3, 4, 3]);
      s.tricks.setAll(0, [1, 3, 3, 6]);
      // Biz: nil batık (−100), eş 4 dedi 3 aldı (nil'in eli sayılmaz) → −40.
      expect(r.teamScore(s, 0), -140);
      // Onlar: 6 dedi 9 aldı → 60 + 3.
      expect(r.teamScore(s, 1), 63);
      s.tricks.setAll(0, [0, 3, 5, 5]);
      expect(r.teamScore(s, 0), 100 + 41);
    });

    test('fazla eller (bag): toplam 10 olunca 100 puan düşer', () {
      // Biz 98 puanda (8 fazla el), bu elde 4 dedik 7 aldık: 3 fazla → 11 → −100.
      final r9 = r.rulesForMatch(1, [
        [98, 40],
      ]) as SpadesRules;
      expect(r9.bags0, 8);
      final s = r9.deal(buildDeck(), 3);
      s.bids.setAll(0, [2, 3, 2, 3]);
      s.tricks.setAll(0, [4, 3, 3, 3]);
      expect(r9.handScores(s)[0], 43);
      expect(r9.matchPoints(s)[0], 43 - 100);
      expect(r9.matchPoints(s)[1], 60);
      // Eksi puanda da birler basamağı fazla eli tutar (−37 = −40 + 3).
      expect((r.rulesForMatch(2, [
        [-37, 0],
      ]) as SpadesRules)
          .bags0, 3);
    });

    test('maça kırılmadan maçayla çıkılmaz', () {
      final s = _play(r, [
        [c(5, kSpades), c(6, kDiamonds)],
        [c(2, kClubs)],
        [c(3, kClubs)],
        [c(4, kClubs)],
      ], trump: kSpades);
      expect(r.legalPlays(s, 0), [c(6, kDiamonds)]);
    });
  });

  // ------------------------------------------------------------------ Briç
  group('Kontrat Briç', () {
    const r = ContractBridgeRules();
    int bid(int level, int strain) => 1 + (level - 1) * 5 + strain;

    test('ilan eden, son rengi tarafında ilk söyleyendir (eşi yükseltse de)', () {
      final s = r.deal(r.deck(), 3); // 0 başlar
      r.applyBid(s, 0, bid(1, 2)); // 1♥
      r.applyBid(s, 1, 0);
      r.applyBid(s, 2, bid(3, 2)); // 3♥ (eş)
      r.applyBid(s, 3, 0);
      r.applyBid(s, 0, 0);
      r.applyBid(s, 1, 0);
      expect(r.biddingOver(s), isTrue);
      r.finishBidding(s);
      expect(s.declarer, 0);
      expect(s.contract, bid(3, 2));
      // İlk kartı ilan edenin solundaki açar.
      expect(s.leader, 1);
    });

    test('rakip araya girse de ilk söyleyen eş ilan eder; kontr bitleri korunur', () {
      final s = r.deal(r.deck(), 0); // 1 başlar
      r.applyBid(s, 1, bid(1, 3)); // 1♠ (koltuk 1)
      r.applyBid(s, 2, bid(2, 0)); // 2♣
      r.applyBid(s, 3, bid(2, 3)); // 2♠ (koltuk 3, eş)
      r.applyBid(s, 0, ContractBridgeRules.double_);
      expect(s.declarer, 1);
      expect(r.doubled(s), 1);
      r.applyBid(s, 1, 0);
      r.applyBid(s, 2, 0);
      r.applyBid(s, 3, 0);
      expect(r.biddingOver(s), isTrue);
      r.finishBidding(s);
      expect(s.declarer, 1);
      expect(s.trump, kSpades);
      expect(r.doubled(s), 1);
    });

    test('eş başka renk söyleyip sonra ortak renge dönülürse rengi ilk söyleyen ilan eder', () {
      final s = r.deal(r.deck(), 3);
      r.applyBid(s, 0, bid(1, 1)); // 1♦ (0)
      r.applyBid(s, 1, 0);
      r.applyBid(s, 2, bid(1, 3)); // 1♠ (2)
      r.applyBid(s, 3, 0);
      r.applyBid(s, 0, bid(2, 1)); // 2♦ (0)
      r.applyBid(s, 1, 0);
      r.applyBid(s, 2, bid(4, 3)); // 4♠ (2 ilk söyledi)
      expect(s.declarer, 2);
    });
  });

  // ------------------------------------------------------------------ Pişti
  group('Pişti', () {
    const r = PistiRules();
    TableState st(List<KCard> table, List<KCard> h0, List<KCard> h1) {
      final s = TableState(seats: 2, hands: [h0, h1], piles: [<KCard>[], table], turn: 0);
      s.vars[0] = -1;
      return s;
    }

    test('tek kartı aynı değerle almak pişti (10); vale ile vale 20; valeyle tek kart pişti değil', () {
      var s = st([c(7, kClubs)], [c(7, kHearts), c(2, kDiamonds)], [c(3, kDiamonds), c(4, kDiamonds)]);
      r.apply(s, TAction(0, [c(7, kHearts)]));
      expect(s.scores[0], 10);
      s = st([c(11, kClubs)], [c(11, kHearts), c(2, kDiamonds)], [c(3, kDiamonds), c(4, kDiamonds)]);
      r.apply(s, TAction(0, [c(11, kHearts)]));
      expect(s.scores[0], 20);
      s = st([c(9, kClubs)], [c(11, kHearts), c(2, kDiamonds)], [c(3, kDiamonds), c(4, kDiamonds)]);
      r.apply(s, TAction(0, [c(11, kHearts)]));
      expect(s.scores[0], 0);
      expect(s.captured[0].length, 2);
    });

    test('kart puanları: as ve vale 1, sinek 2 = 2, karo 10 = 3, çok kart 3', () {
      final s = st([], [], []);
      s.captured[0].addAll([c(2, kClubs), c(10, kDiamonds), c(1, kSpades), c(11, kHearts), c(5, kSpades)]);
      s.captured[1].addAll([c(1, kHearts)]);
      expect(r.finalScores(s), [2 + 3 + 1 + 1 + 3, 1]);
    });

    test('elin sonunda masada kalanları son alan alır', () {
      final s = st([c(9, kClubs)], [c(4, kHearts)], [c(5, kDiamonds)]);
      s.vars[0] = 1;
      r.apply(s, TAction(0, [c(4, kHearts)]));
      r.apply(s, TAction(0, [c(5, kDiamonds)]));
      expect(s.over, isTrue);
      expect(s.captured[1].length, 3);
    });
  });

  // ------------------------------------------------------------------ Papaz Kaçtı
  group('Papaz Kaçtı', () {
    test('sonda elinde kalan papaz hangisi olursa olsun kaybeden −5', () {
      const r = OldMaidRules();
      final s = TableState(seats: 3, hands: [<KCard>[], [c(13, kDiamonds)], <KCard>[]], piles: [<KCard>[]]);
      s
        ..over = true
        ..scores.setAll(0, [2, 0, 1]);
      expect(r.finalScores(s), [2, -5, 1]);
    });
  });

  // ------------------------------------------------------------------ 31
  group('31', () {
    test('kapatandan sonra diğer iki oyuncu da son kez oynar', () {
      const r = ThirtyOneRules();
      final s = r.deal(buildDeck(), 2); // 0 başlar
      expect(s.turn, 0);
      r.apply(s, const TAction(3));
      expect(s.over, isFalse);
      for (final p in [1, 2]) {
        expect(s.turn, p);
        expect(s.over, isFalse, reason: 'koltuk $p oynamadan bitti');
        r.apply(s, const TAction(1));
        // 31 tesadüfen olmasın diye elin en düşük kartını at.
        final h = s.hands[p];
        r.apply(s, TAction(0, [h.first]));
        if (s.over && ThirtyOneRules.handValue(s.hands[p]) == 31) return;
      }
      expect(s.over, isTrue);
    });
  });

  // ------------------------------------------------------------------ Remi / Konken
  group('Konken ve remi', () {
    const konken = RummyRules(players: 3, handSize: 13, decks: 2, openMin: 51);

    TableState rummy(RummyRules r, List<List<KCard>> hands, KCard discardTop, {int opened = 0}) {
      final s = TableState(seats: 3, hands: hands, piles: [
        [for (var k = 2; k <= 6; k++) c(k, kDiamonds, 1)],
        [discardTop],
        <KCard>[],
      ]);
      s.vars[1] = opened;
      return s;
    }

    test('Konken: açmamış oyuncu atığı yalnız onunla 51 açabiliyorsa alır', () {
      // Elde 10-J-Q maça + K K papaz (iki renk) + çöp: atıktaki K♣ ile papaz üçlüsü
      // ve seri toplam 30 + 30 = 60 ≥ 51.
      final hand = [c(10, kSpades), c(11, kSpades), c(12, kSpades), c(13, kHearts), c(13, kDiamonds), c(2, kClubs), c(5, kHearts)];
      final s = rummy(konken, [hand, [c(3, kClubs)], [c(4, kClubs)]], c(13, kClubs));
      expect(konken.legalActions(s), contains(const TAction(1, [], 1)));
      konken.apply(s, const TAction(1, [], 1));
      final l = konken.legalActions(s);
      // Alınan kartla açmak zorunlu: atış yok.
      expect(l.every((a) => a.kind == 5 && a.cards.contains(c(13, kClubs))), isTrue);
      // Açılış olmadan alamaz.
      final t = rummy(konken, [[c(2, kClubs), c(5, kHearts), c(9, kDiamonds)], [c(3, kClubs)], [c(4, kClubs)]], c(13, kClubs));
      expect(konken.legalActions(t), isNot(contains(const TAction(1, [], 1))));
    });

    test('Konken: açmış oyuncu atığı ancak per/işleme için alabilir ve kullanmalıdır', () {
      final s = rummy(konken, [[c(7, kHearts), c(8, kHearts), c(2, kClubs)], [c(3, kClubs)], [c(4, kClubs)]], c(9, kHearts), opened: 1);
      expect(konken.legalActions(s), contains(const TAction(1, [], 1)));
      konken.apply(s, const TAction(1, [], 1));
      final l = konken.legalActions(s);
      expect(l, isNotEmpty);
      expect(l.every((a) => a.cards.contains(c(9, kHearts)) && a.kind != 0), isTrue);
      final t = rummy(konken, [[c(7, kHearts), c(2, kClubs)], [c(3, kClubs)], [c(4, kClubs)]], c(13, kSpades), opened: 1);
      expect(konken.legalActions(t), isNot(contains(const TAction(1, [], 1))));
    });

    test('Remi: atıktan alınan kart aynı turda geri atılmaz', () {
      const r = RummyRules();
      final s = rummy(r, [[c(2, kClubs), c(9, kDiamonds)], [c(3, kClubs)], [c(4, kClubs)]], c(13, kSpades));
      r.apply(s, const TAction(1, [], 1));
      final discards = r.legalActions(s).where((a) => a.kind == 0).map((a) => a.cards.first).toSet();
      expect(discards, {c(2, kClubs), c(9, kDiamonds)});
    });

    test('Gin: atıktan alınan kart aynı turda geri atılmaz', () {
      const g = GinRummyRules();
      final s = g.deal(buildDeck(), 1);
      final top = s.piles[1].last;
      g.apply(s, const TAction(1, [], 1));
      expect(g.legalActions(s).where((a) => a.cards.contains(top)), isEmpty);
    });

    test('per denetimi: K-A-2 seri değil, Q-K-A seri; aynı renkten iki kart küt olmaz', () {
      expect(isRunMeld([c(13, kSpades), c(1, kSpades), c(2, kSpades)]), isFalse);
      expect(isRunMeld([c(12, kSpades), c(13, kSpades), c(1, kSpades)]), isTrue);
      expect(isSetMeld([c(7, kSpades), c(7, kSpades, 1), c(7, kHearts)]), isFalse);
      expect(isSetMeld([c(7, kSpades), c(7, kClubs), c(7, kHearts)]), isTrue);
    });
  });
}
