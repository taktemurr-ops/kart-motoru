// Bağımsız QA turu (28.11): botlar birbirine karşı yüzlerce el oynar.
// Her hamlenin yasal olduğu, elin bittiği, kartların kaybolmadığı/çoğalmadığı,
// puanların makul olduğu ve tek tarafın hep kazanmadığı denetlenir.
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/rng.dart';

final _trick = <String, TrickRules>{
  'batak': const BatakRules(),
  'batak-esli': const BatakRules(pairs: true),
  'batak-kozmaca': const BatakRules(spadesTrump: true),
  'batak-esli-kozmaca': const BatakRules(pairs: true, spadesTrump: true),
  'batak-buyuk': const BatakRules(minBid: 7),
  'batak-esli-buyuk': const BatakRules(pairs: true, minBid: 8),
  'king': const KingRules(),
  'hearts': const HeartsRules(),
  'hearts-sol': const HeartsRules(passDir: 0),
  'spades': const SpadesRules(),
  'bric': const ContractBridgeRules(),
  'whist': const WhistRules(),
  'ohhell': const OhHellRules(cards: 7),
  'briscola': const BriscolaRules(),
  'sueca': const SuecaRules(),
  'euchre': const EuchreRules(),
  'belot': const BeloteRules(),
  'jass': const BeloteRules(jass: true),
  'klaverjas': const BeloteRules(alwaysTrump: true),
  'pinokl': const PinochleRules(),
  'skat': const SkatRules(),
  'koyun-basi': const SheepsheadRules(),
  'bezik': const BezikRules(),
  'doppelkopf': const DoppelkopfRules(),
  'tarneeb': const TarneebRules(),
  'hokm': const HokmRules(),
  'baloot': const BalootRules(),
  'yirmi-dokuz': const TwentyNineRules(),
  'tarok': const TarotRules(),
};

final _table = <String, TableRules>{
  'pisti': const PistiRules(),
  'scopa': const ScopaRules(),
  'toplam-al': const CassinoRules(),
  'renk-esle': const ColorMatchRules(),
  'savas': const WarRules(),
  'baskan': const PresidentRules(),
  'papaz-kacti': const OldMaidRules(),
  'balik-tut': const GoFishRules(),
  'blof': const CheatRules(),
  '31': const ThirtyOneRules(),
  'cribbage': const CribbageRules(),
  'durak': const DurakRules(),
  'kart-remi': const RummyRules(),
  'konken': const RummyRules(players: 3, handSize: 13, decks: 2, openMin: 51),
  'asamali-remi': const RummyRules(players: 3, handSize: 10, contract: [false, true]),
  'gin-remi': const GinRummyRules(),
  'kanasta': const CanastaRules(),
  'el-ve-ayak': const CanastaRules(handAndFoot: true),
  'cincon': const ChinchonRules(),
  'burako': const BurakoRules(),
};

/// Bir eli baştan sona oynatır; ihlalleri [errors]'a yazar.
TrickState _playTrick(TrickRules rules, int seed, List<String> errors, {int samples = 0}) {
  final r = SeededRandom(seed * 7919 + 13);
  final deck = rules.deck();
  shuffleCards(deck, r);
  final dealer = seed % rules.seats;
  final s = rules.deal(deck, dealer);
  final ais = [for (var p = 0; p < rules.seats; p++) TrickAI(rules, samples, r)];
  var guard = 0;
  while (s.phase != TrickPhase.over && guard++ < 3000) {
    final seat = s.turn;
    if (s.phase == TrickPhase.bidding) {
      final legal = rules.legalBids(s, seat);
      if (legal.isEmpty) {
        errors.add('seed $seed: koltuk $seat için yasal ihale yok');
        break;
      }
      final b = ais[seat].bid(s, seat);
      if (!legal.contains(b)) errors.add('seed $seed: yasadışı ihale $b (yasal: $legal)');
      rules.applyBid(s, seat, b);
      if (rules.biddingOver(s)) rules.finishBidding(s);
      continue;
    }
    final acts = rules.playActions(s, seat);
    final a = ais[seat].action(s, seat);
    if (a != null) {
      if (!acts.contains(a)) errors.add('seed $seed: yasadışı kartsız hamle $a');
      rules.applyPlayAction(s, seat, a);
      continue;
    }
    final legal = rules.legalPlays(s, seat);
    if (legal.isEmpty) {
      errors.add('seed $seed: koltuk $seat için yasal kart yok (el: ${s.hands[seat]})');
      break;
    }
    if (legal.any((c) => !s.hands[seat].contains(c))) errors.add('seed $seed: elde olmayan kart yasal sayıldı');
    final c = ais[seat].play(s, seat);
    if (!legal.contains(c)) errors.add('seed $seed: yasadışı kart $c');
    rules.play(s, seat, c);
  }
  if (s.phase != TrickPhase.over) errors.add('seed $seed: el bitmedi');
  final seen = <KCard>{};
  for (final c in s.played) {
    if (!seen.add(c)) errors.add('seed $seed: kart iki kez oynandı: $c');
  }
  if (s.trick.isNotEmpty) errors.add('seed $seed: el sonunda masada kart kaldı');
  final sc = rules.handScores(s);
  if (sc.any((x) => x.abs() > 100000)) errors.add('seed $seed: absürt puan $sc');
  if (rules.partnerships && s.seats == 4) {
    final team = [for (var p = 0; p < 4; p++) rules.teammates(s, p, (p + 2) % 4)];
    if (team.every((x) => x) && (sc[0] != sc[2] || sc[1] != sc[3])) {
      errors.add('seed $seed: eşlerin puanı farklı $sc');
    }
  }
  return s;
}

TableState _playTable(TableRules rules, int seed, List<String> errors) {
  final r = SeededRandom(seed * 104729 + 7);
  final deck = rules.deck();
  shuffleCards(deck, r);
  final s = rules.deal(deck, seed % rules.seats);
  final total = deck.length;
  var guard = 0;
  final limit = rules is CheatRules ? 1500 : 6000;
  while (!s.over && guard++ < limit) {
    final legal = rules.legalActions(s);
    if (legal.isEmpty) {
      errors.add('seed $seed: yasal hamle yok (sıra ${s.turn})');
      break;
    }
    final a = rules.quick(s, r);
    if (!legal.contains(a)) {
      errors.add('seed $seed: yasadışı hamle $a');
      break;
    }
    rules.apply(s, a);
  }
  // Blöf: iki hızlı (en kolay) bot birbirinin yanlış itirazlarıyla dengede
  // kalır; oyunu oyuncu ya da güçlü bot bitirir (bölüm doğrulaması bunu sınar).
  if (!s.over && rules is! CheatRules) errors.add('seed $seed: oyun bitmedi ($guard hamle)');
  final sc = rules.finalScores(s);
  if (sc.any((x) => x.abs() > 100000)) errors.add('seed $seed: absürt puan $sc');
  final back = TableState.fromJson(s.serialize());
  if (back.serialize() != s.serialize()) errors.add('seed $seed: kayıt geri yüklenemedi');
  // Kart korunumu (yalnız tek yerde tutulan oyunlarda: perler gösterim kopyası tutan
  // remi ailesi hariç).
  if (rules is PistiRules || rules is DurakRules || rules is OldMaidRules || rules is CheatRules || rules is PresidentRules) {
    final all = <KCard>[
      for (final h in s.hands) ...h,
      for (final p in s.piles) ...p,
      if (rules is! OldMaidRules) for (final c in s.captured) ...c,
    ];
    if (all.length != total || all.toSet().length != total) {
      errors.add('seed $seed: kart sayısı ${all.length}/${all.toSet().length} ≠ $total');
    }
  }
  return s;
}

bool _partner(Object rules, int a, int b) =>
    (rules is TrickRules && rules.partnerships && rules.seats == 4 && (a - b).abs() == 2) ||
    (rules is TableRules && rules.partnerships && rules.seats == 4 && (a - b).abs() == 2);

void main() {
  _trick.forEach((name, rules) {
    test('el alma $name: 200 el, yasal hamle, bitiş, korunum, puan', () {
      final errors = <String>[];
      final wins = List<int>.filled(rules.seats, 0);
      for (var seed = 0; seed < 200; seed++) {
        final s = _playTrick(rules, seed, errors, samples: seed % 25 == 0 ? 3 : 0);
        if (rules.thrownIn(s)) continue;
        final sc = rules.handScores(s);
        var best = 0;
        for (var p = 1; p < sc.length; p++) {
          if (sc[p] > sc[best]) best = p;
        }
        // Berabere en yüksekler sayılmaz (eşli oyunlarda eşler hariç).
        final ties = [for (var p = 0; p < sc.length; p++) if (sc[p] == sc[best] && p != best && !(_partner(rules, p, best))) p];
        if (ties.isEmpty) wins[best]++;
        if (errors.length > 20) break;
      }
      // ignore: avoid_print
      print('$name kazanan koltuk dağılımı: $wins');
      expect(errors, isEmpty, reason: errors.take(10).join('\n'));
      // Tek koltuk ezici biçimde kazanmamalı (eşit botlar).
      final played = wins.fold<int>(0, (a, b) => a + b);
      if (played >= 100) {
        for (var p = 0; p < wins.length; p++) {
          expect(wins[p], lessThan(played * 0.8), reason: '$name koltuk $p hep kazanıyor: $wins');
        }
      }
    });
  });

  _table.forEach((name, rules) {
    test('masa $name: 150 oyun, yasal hamle, bitiş, puan', () {
      final errors = <String>[];
      final wins = List<int>.filled(rules.seats, 0);
      for (var seed = 0; seed < 150; seed++) {
        final s = _playTable(rules, seed, errors);
        final sc = rules.finalScores(s);
        var best = 0;
        for (var p = 1; p < sc.length; p++) {
          if (sc[p] > sc[best]) best = p;
        }
        // Berabere en yüksekler sayılmaz (eşli oyunlarda eşler hariç).
        final ties = [for (var p = 0; p < sc.length; p++) if (sc[p] == sc[best] && p != best && !(_partner(rules, p, best))) p];
        if (ties.isEmpty) wins[best]++;
        if (errors.length > 20) break;
      }
      // ignore: avoid_print
      print('$name kazanan koltuk dağılımı: $wins');
      expect(errors, isEmpty, reason: errors.take(10).join('\n'));
    });
  });

  test('Batak: yapay zekâ ihalesini çoğunlukla tutturur, saçma ihale vermez', () {
    const rules = BatakRules();
    var made = 0, n = 0;
    final errors = <String>[];
    for (var seed = 0; seed < 60; seed++) {
      final s = _playTrick(rules, seed, errors, samples: 8);
      if (s.declarer < 0) continue;
      n++;
      if (s.tricks[s.declarer] >= s.contract) made++;
    }
    // ignore: avoid_print
    print('Batak ihale tutturma: $made / $n');
    expect(errors, isEmpty);
    expect(made, greaterThan(n * 0.45), reason: 'ihale tutturma oranı çok düşük: $made/$n');
  });
}
