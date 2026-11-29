import 'dart:math' as math;

import 'package:studio_core/core/rng.dart';
import 'package:studio_core/core/strings.dart';

import 'cards.dart';
import 'kart_texts.dart';
import 'table_engine.dart';
import 'tile_painter.dart';

// ======================================================================
// Okey taşlarının anlamı ve per denetimi

/// Göstergeden okey türü: aynı renk, bir büyük sayı (13'ten sonra 1).
int okeyKindFrom(KCard indicator) => okeyColor(indicator) * 13 + okeyNumber(indicator) % 13;

/// Taşın anlamı: -1 joker (okey), aksi halde renk * 13 + (sayı - 1).
/// Sahte okey, okeyin yerine geçer.
int okeyMeaning(KCard t, int okeyKind) {
  if (isOkeyFalseJoker(t)) return okeyKind;
  return t % 52 == okeyKind ? -1 : t % 52;
}

const _okeyDots = ['🟡', '🔵', '⚫', '🔴'];
String okeyName(int meaning) => meaning < 0 ? '★' : '${_okeyDots[meaning ~/ 13]}${meaning % 13 + 1}';

/// Bütün taşlar perlere (en az 3'lü set ya da seri) bölünebiliyor mu?
bool okeyAllGrouped(List<int> meanings) {
  final cnt = List.filled(52, 0);
  var w = 0;
  for (final m in meanings) {
    if (m < 0) {
      w++;
    } else {
      cnt[m]++;
    }
  }
  return _grp(cnt, w);
}

bool _grp(List<int> cnt, int w) {
  var f = -1;
  for (var i = 0; i < 52; i++) {
    if (cnt[i] > 0) {
      f = i;
      break;
    }
  }
  if (f < 0) return w == 0 || w >= 3;
  final c = f ~/ 13, n0 = f % 13;
  cnt[f]--;
  try {
    // Set: aynı sayı, farklı renkler (3 ya da 4).
    final others = [for (var oc = 0; oc < 4; oc++) if (oc != c && cnt[oc * 13 + n0] > 0) oc * 13 + n0];
    for (var mask = 0; mask < 1 << others.length; mask++) {
      final pick = [for (var k = 0; k < others.length; k++) if ((mask >> k) & 1 == 1) others[k]];
      for (var wu = 0; wu <= w; wu++) {
        final size = 1 + pick.length + wu;
        if (size < 3 || size > 4) continue;
        for (final x in pick) {
          cnt[x]--;
        }
        final ok = _grp(cnt, w - wu);
        for (final x in pick) {
          cnt[x]++;
        }
        if (ok) return true;
      }
    }
    // Seri: aynı renk, ardışık. Konum 13, 13'ten sonraki 1'dir.
    bool ext(int s, int e, int wl, int len) {
      if (len >= 3 && _grp(cnt, wl)) return true;
      final nx = e + 1;
      if (nx > 13 || (nx == 13 && s == 0)) return false;
      final idx = c * 13 + nx % 13;
      if (cnt[idx] > 0) {
        cnt[idx]--;
        final ok = ext(s, nx, wl, len + 1);
        cnt[idx]++;
        if (ok) return true;
      }
      return wl > 0 && ext(s, nx, wl - 1, len + 1);
    }

    for (var s = n0 - (w < n0 ? w : n0); s <= n0; s++) {
      if (ext(s, n0, w - (n0 - s), n0 - s + 1)) return true;
    }
    if (n0 == 0) {
      // 1, serinin sonunda (… 12, 13, 1).
      bool fill(int pos, int wl) {
        if (pos > 12) return _grp(cnt, wl);
        final idx = c * 13 + pos;
        if (cnt[idx] > 0) {
          cnt[idx]--;
          final ok = fill(pos + 1, wl);
          cnt[idx]++;
          if (ok) return true;
        }
        return wl > 0 && fill(pos + 1, wl - 1);
      }

      for (var s = 11; s >= 1; s--) {
        if (fill(s, w)) return true;
      }
    }
    return false;
  } finally {
    cnt[f]++;
  }
}

/// Yedi (ya da [need]) çift: aynı taşlar ya da joker + herhangi bir taş.
int okeyPairCount(List<int> meanings) {
  final cnt = <int, int>{};
  var w = 0;
  for (final m in meanings) {
    if (m < 0) {
      w++;
    } else {
      cnt[m] = (cnt[m] ?? 0) + 1;
    }
  }
  var pairs = 0, singles = 0;
  for (final v in cnt.values) {
    pairs += v ~/ 2;
    singles += v % 2;
  }
  final use = math.min(w, singles);
  return pairs + use + (w - use) ~/ 2;
}

/// Tek bir grubun (set ya da seri) değeri; geçersizse -1. Jokerler temsil
/// ettikleri sayıyla sayılır. [wrap]: 1, 13'ün ardından gelebilir (12-13-1;
/// Okey'de geçerli, 101 Okey'de geçersiz — pagat.com/rummy/okey101.html).
int okeyGroupValue(List<int> meanings, {bool wrap = true}) {
  if (meanings.length < 3) return -1;
  final nat = meanings.where((m) => m >= 0).toList();
  final w = meanings.length - nat.length;
  if (nat.isEmpty) return -1;
  // Set
  if (meanings.length <= 4 && nat.every((m) => m % 13 == nat.first % 13) && nat.map((m) => m ~/ 13).toSet().length == nat.length) {
    return (nat.first % 13 + 1) * meanings.length;
  }
  // Seri
  if (nat.map((m) => m ~/ 13).toSet().length != 1) return -1;
  final len = meanings.length;
  // Doğal taşların konumları; 1 hem 0 hem 13 olabilir.
  for (final hiAce in [false, if (wrap) true]) {
    final pos = [for (final m in nat) (m % 13 == 0 && hiAce) ? 13 : m % 13]..sort();
    if (pos.toSet().length != pos.length) continue;
    final span = pos.last - pos.first + 1;
    if (span > len) continue;
    final gaps = span - pos.length;
    if (gaps > w) continue;
    // Kalan jokerleri olabildiğince yukarı, sığmazsa aşağı yerleştir.
    var s = pos.first;
    var e = pos.last + (w - gaps);
    final top = pos.first == 0 ? 12 : 13;
    if (e > top) {
      s -= e - top;
      e = top;
    }
    if (s < 0 || (s == 0 && e == 13)) continue;
    var v = 0;
    for (var p = s; p <= e; p++) {
      v += p == 13 ? 1 : p + 1;
    }
    return v;
  }
  return -1;
}

/// Elin en iyi bölünüşü: perlere giren en çok taş ve dışarıda kalan doğal
/// taşların anlamları. Durumlar not alınarak bir kez aranır.
(int, List<int>) okeyCoverPlan(List<int> meanings) {
  final cnt = List.filled(52, 0);
  var w = 0;
  for (final m in meanings) {
    if (m < 0) {
      w++;
    } else {
      cnt[m]++;
    }
  }
  final memo = <(int, int, int), int>{};
  (int, int, int) key(int wl) {
    var lo = 0, hi = 0;
    for (var i = 0; i < 26; i++) {
      lo |= cnt[i] << (2 * i);
      hi |= cnt[26 + i] << (2 * i);
    }
    return (lo, hi, wl);
  }

  // Bir durumdaki seçenekler: (kullanılan doğal taşlar, kullanılan joker, kapsanan).
  List<(List<int>, int, int)> options(int wl) {
    var f = -1;
    for (var i = 0; i < 52; i++) {
      if (cnt[i] > 0) {
        f = i;
        break;
      }
    }
    if (f < 0) return const [];
    final out = <(List<int>, int, int)>[([f], 0, 0)];
    final c = f ~/ 13, n0 = f % 13;
    final others = [for (var oc = 0; oc < 4; oc++) if (oc != c && cnt[oc * 13 + n0] > 0) oc * 13 + n0];
    for (var mask = 0; mask < 1 << others.length; mask++) {
      final pick = [f, for (var k = 0; k < others.length; k++) if ((mask >> k) & 1 == 1) others[k]];
      for (var wu = 0; wu <= wl; wu++) {
        final size = pick.length + wu;
        if (size >= 3 && size <= 4) out.add((pick, wu, size));
      }
    }
    // Seriler: f'nin önü jokerle doldurulabilir, arkası taş ya da jokerle uzar.
    for (var st = n0 - (wl < n0 ? wl : n0); st <= n0; st++) {
      final used = <int>[f];
      var wu = n0 - st;
      cnt[f]--;
      final taken = <int>[];
      for (var e = n0 + 1; e <= 13; e++) {
        if (e == 13 && st == 0) break;
        final idx = c * 13 + e % 13;
        if (cnt[idx] > 0) {
          cnt[idx]--;
          taken.add(idx);
          used.add(idx);
        } else if (wu < wl) {
          wu++;
        } else {
          break;
        }
        final len = e - st + 1;
        if (len >= 3) out.add((List.of(used), wu, len));
      }
      if (n0 - st + 1 >= 3) out.add(([f], n0 - st, n0 - st + 1));
      for (final x in taken) {
        cnt[x]++;
      }
      cnt[f]++;
    }
    if (n0 == 0) {
      // 1 sonda: … 12, 13, 1.
      for (var st = 11; st >= 1; st--) {
        final used = <int>[f];
        var wu = 0;
        var ok = true;
        for (var pos = st; pos <= 12; pos++) {
          final idx = c * 13 + pos;
          final have = cnt[idx] - used.where((x) => x == idx).length;
          if (have > 0) {
            used.add(idx);
          } else if (wu < wl) {
            wu++;
          } else {
            ok = false;
            break;
          }
        }
        if (ok) out.add((used, wu, 14 - st));
      }
    }
    return out;
  }

  int best(int wl) {
    final k = key(wl);
    final m = memo[k];
    if (m != null) return m;
    var v = 0;
    for (final (used, wu, cov) in options(wl)) {
      for (final x in used) {
        cnt[x]--;
      }
      final r = cov + best(wl - wu);
      for (final x in used) {
        cnt[x]++;
      }
      if (r > v) v = r;
    }
    memo[k] = v;
    return v;
  }

  final total = best(w);
  // Çözümü yeniden kur; dışarıda kalan taşları topla.
  final skipped = <int>[];
  var wl = w;
  while (true) {
    final opts = options(wl);
    if (opts.isEmpty) break;
    final target = best(wl);
    var found = false;
    for (final (used, wu, cov) in opts) {
      for (final x in used) {
        cnt[x]--;
      }
      final r = cov + best(wl - wu);
      if (r == target) {
        if (cov == 0) skipped.add(used.first);
        wl -= wu;
        found = true;
        break;
      }
      for (final x in used) {
        cnt[x]++;
      }
    }
    if (!found) break;
  }
  return (total, skipped);
}

/// Ucuz taş değeri: komşuları (aynı sayı başka renk, aynı renk ±1/±2) çok olan
/// taş tutulur. Joker hiç atılmaz.
int okeyKeepScore(List<int> m, int i) {
  final x = m[i];
  if (x < 0) return 1000;
  var sc = 0;
  final colors = <int>{};
  for (var j = 0; j < m.length; j++) {
    if (j == i || m[j] < 0) continue;
    final y = m[j];
    if (y == x) sc += 3;
    if (y % 13 == x % 13 && y ~/ 13 != x ~/ 13) colors.add(y ~/ 13);
    if (y ~/ 13 == x ~/ 13) {
      final d = ((y % 13) - (x % 13)).abs();
      if (d == 1 || d == 12) sc += 4;
      if (d == 2 || d == 11) sc += 2;
    }
  }
  return sc + colors.length * 4;
}

// ======================================================================
// Okey

/// Okey: 106 taş, gösterge ve okey. Sırası gelen ya desteden ya da önceki
/// oyuncunun attığı taşı alır, sonra bir taş atar. 14 taşın hepsi perlere
/// (set ya da seri) ya da yedi çifte ayrılınca son taşı atıp eli bitirir.
///
/// piles: 0 deste (kapalı), 1 atık, 2 gösterge.
/// vars: 0 aşama (0 çek, 1 at), 1 okey türü, 2 bitiren + 1.
class OkeyRules extends TableRules {
  final int players;
  final bool partners;

  /// Katlamalı: çiftle ya da okey atarak bitirmek puanı ikiye katlar
  /// (ikisi birden dört kat); göstergeyi elinde tutan başta 1 puan alır.
  final bool doubling;

  /// Göstergenin eşini elinde tutan gösterir: diğerleri 1 puan kaybeder
  /// (maçta her zaman; Katlamalı'da bölümde de).
  final bool showIndicator;

  /// Rakip ustalığı (1..10): düşük düzeyde bot ara sıra zayıf taş atar,
  /// işine yarayan atığı kaçırır; 10'da hep en iyi bildiğini oynar.
  final int skill;

  /// Ev kuralı "renkli okey katı": bitiren elin bütün taşları (okey hariç)
  /// tek renkse kazanılan puan iki kat.
  final bool colorOkey;

  /// Ev kuralı "çiftten bitene kat" (varsayılan açık): yedi çiftle bitiren
  /// iki kat yazar; kapalıysa normal bitiş sayılır.
  final bool pairBonus;
  const OkeyRules({
    this.players = 4,
    this.partners = false,
    this.doubling = false,
    this.showIndicator = false,
    this.skill = 10,
    this.colorOkey = false,
    this.pairBonus = true,
  });

  @override
  TableRules withHouseRules(Map<String, Object> r) {
    if (r.isEmpty) return this;
    bool b(String k, bool d) => r[k] is bool ? r[k] as bool : d;
    return OkeyRules(
        players: players,
        partners: partners,
        doubling: doubling,
        showIndicator: showIndicator,
        skill: skill,
        colorOkey: b('colorOkey', colorOkey),
        pairBonus: b('doubleFinish', pairBonus));
  }

  /// Taşların (okeyler hariç) hepsi aynı renkte mi.
  bool oneColour(TableState s, Iterable<KCard> tiles) {
    final cols = {for (final t in tiles) if (okeyMeaning(t, kind(s)) >= 0) okeyMeaning(t, kind(s)) ~/ 13};
    return cols.length == 1;
  }

  /// Taş oyunlarında Monte Carlo benzetimi yerine güçlü sezgisel oyuncu: el
  /// çok uzun, rastgele benzetimler okey atmak gibi garip hamleler seçebiliyordu.
  @override
  bool get heuristicAI => true;

  @override
  TableRules forDifficulty(int difficulty) => OkeyRules(
      players: players,
      partners: partners,
      doubling: doubling,
      showIndicator: showIndicator,
      skill: difficulty.clamp(1, 10),
      colorOkey: colorOkey,
      pairBonus: pairBonus);

  /// Zayıf hamle olasılığı: 1. düzeyde %45, 10. düzeyde hiç.
  bool blunder(SeededRandom r) => r.nextInt(100) < (10 - skill.clamp(1, 10)) * 5;

  /// Masada her koltuğun son attığı taş (+1; 0 boş): köşelerde gösterilir.
  static const discardVar = 4;
  int lastDiscard(TableState s, int seat) => s.vars.length > discardVar + seat ? s.vars[discardVar + seat] - 1 : -1;

  /// Maç: herkes 20 puanla başlar. Biri bitirince diğerleri 2 (okey atarak
  /// ya da çiftle 4) puan kaybeder; göstergeyi gösteren için diğerleri 1
  /// kaybeder. Puanı sıfıra inen olunca maç biter, en yüksek kazanır.
  @override
  MatchFormat get matchFormat => const MatchFormat(start: 20);

  @override
  TableRules rulesForMatch(int deal, List<List<int>> history) => OkeyRules(
      players: players,
      partners: partners,
      doubling: doubling,
      showIndicator: true,
      skill: skill,
      colorOkey: colorOkey,
      pairBonus: pairBonus);

  /// Elin kazandırdığı puanlar diğerlerinden düşülür (eşli oyunda karşı taraftan).
  @override
  List<int> matchPoints(TableState s) {
    final sc = s.scores;
    if (partners) {
      return [for (var p = 0; p < seats; p++) -sc[(p + 1) % seats]];
    }
    final sum = sc.fold<int>(0, (a, b) => a + b);
    return [for (var p = 0; p < seats; p++) -(sum - sc[p])];
  }

  @override
  String? matchLabel(String lang) => '${kt(lang, 'startPts')}: 20  ·  ${kt(lang, 'okeyDown')}';

  @override
  int get seats => players;
  @override
  bool get partnerships => partners;
  @override
  int get tileStyle => kTileOkey;
  @override
  double get tileAspect => 1.38;
  @override
  List<KCard> deck() => [for (var i = 0; i < 106; i++) i];

  static const _labelsIndicator = [
    'Gösterge', 'Indicator', 'Anzeiger', 'Indicador', 'Indicateur', 'المؤشر', 'نشانگر', 'מחוון', 'اشارہ', 'Указатель', 'Покажчик', 'Wskaźnik', 'Ukazatel', 'Indicator', 'Jelző', 'Δείκτης', 'Indicatore', 'Indicador', 'Wijzer', 'Visare', 'Viser', 'Viser', 'Osoitin', '表示牌', '표시패', '指示牌', 'संकेतक', 'নির্দেশক', 'Penunjuk', 'Penunjuk', 'ตัวบอก', 'Quân chỉ', 'Tagapagpahiwatig',
  ];

  /// Göstergenin 33 dilde adı.
  static const indicatorLabels = _labelsIndicator;

  @override
  List<PileView> get pileViews => const [
        PileView('Deste', 'Stock', faceUp: false),
        PileView('Atık', 'Discard'),
        PileView('Gösterge', 'Indicator', labels: _labelsIndicator),
      ];

  int kind(TableState s) => s.vars[1];
  List<int> meanings(TableState s, List<KCard> tiles) => [for (final t in tiles) okeyMeaning(t, kind(s))];

  @override
  TableState deal(List<KCard> shuffled, int dealer) {
    final deck = List.of(shuffled);
    var ind = deck.removeLast();
    while (isOkeyFalseJoker(ind)) {
      deck.insert(0, ind);
      ind = deck.removeLast();
    }
    final starter = (dealer + 1) % seats;
    final hands = [for (var p = 0; p < seats; p++) <KCard>[]];
    for (var p = 0; p < seats; p++) {
      for (var k = 0; k < 14; k++) {
        hands[p].add(deck.removeLast());
      }
    }
    hands[starter].add(deck.removeLast());
    final s = TableState(seats: seats, hands: hands, piles: [deck, [], [ind]], turn: starter);
    s.vars[1] = okeyKindFrom(ind);
    s.vars[0] = 1;
    for (final h in hands) {
      _sort(s, h);
    }
    if (doubling || showIndicator) {
      // Göstergenin eşini elinde tutan 1 puan alır.
      for (var p = 0; p < seats; p++) {
        if (hands[p].any((t) => t != ind && !isOkeyFalseJoker(t) && t % 52 == ind % 52)) _award(s, p, 1);
      }
    }
    return s;
  }

  void _award(TableState s, int p, int pts) {
    s.scores[p] += pts;
    if (partners) s.scores[(p + 2) % seats] += pts;
  }

  void _sort(TableState s, List<KCard> h) {
    final k = kind(s);
    h.sort((a, b) {
      final ma = okeyMeaning(a, k), mb = okeyMeaning(b, k);
      return (ma < 0 ? 999 : ma).compareTo(mb < 0 ? 999 : mb);
    });
  }

  /// [hand] taşlarından [d] atılınca kalan el bitmiş mi? 1 per, 2 çift, 0 değil.
  int _finishKind(TableState s, List<KCard> hand, KCard d) {
    final rest = [...hand]..remove(d);
    final m = meanings(s, rest);
    if (okeyAllGrouped(m)) return 1;
    if (okeyPairCount(m) >= 7) return 2;
    return 0;
  }

  @override
  List<TAction> legalActions(TableState s) {
    if (s.over) return const [];
    final h = s.hands[s.turn];
    if (s.vars[0] == 0) {
      return [
        const TAction(1, [], 0),
        if (s.piles[1].isNotEmpty) const TAction(1, [], 1),
      ];
    }
    final out = <TAction>[];
    final seen = <int>{};
    for (final t in h) {
      final key = isOkeyFalseJoker(t) ? 200 : t % 52;
      if (!seen.add(key)) continue;
      if (_finishKind(s, h, t) > 0) out.add(TAction(9, [t]));
      out.add(TAction(0, [t]));
    }
    return out;
  }

  @override
  void apply(TableState s, TAction a) {
    final p = s.turn;
    final h = s.hands[p];
    s.lastSeat = p;
    s.last = a;
    switch (a.kind) {
      case 1:
        if (a.target == 1 && s.piles[1].isNotEmpty) {
          h.add(s.piles[1].removeLast());
          _setDiscard(s, (p - 1 + seats) % seats, -1);
        } else {
          if (s.piles[0].isEmpty) {
            s.over = true; // deste bitti: kimse kazanmadı
            return;
          }
          h.add(s.piles[0].removeLast());
        }
        _sort(s, h);
        s.vars[0] = 1;
      case 9:
        final t = a.cards.first;
        var kindDone = _finishKind(s, h, t);
        if (kindDone == 2 && !pairBonus) kindDone = 1;
        h.remove(t);
        final flush = colorOkey && oneColour(s, h);
        s.piles[1].add(t);
        _setDiscard(s, p, t);
        var pts = 2;
        final okeyOut = okeyMeaning(t, kind(s)) < 0;
        if (doubling) {
          if (kindDone == 2) pts *= 2;
          if (okeyOut) pts *= 2;
        } else if (kindDone == 2 || okeyOut) {
          pts = 4;
        }
        if (flush) pts *= 2;
        _award(s, p, pts);
        s.vars[2] = p + 1;
        s.over = true;
      default:
        h.remove(a.cards.first);
        s.piles[1].add(a.cards.first);
        _setDiscard(s, p, a.cards.first);
        s.vars[0] = 0;
        s.turn = (p + 1) % seats;
    }
  }

  void _setDiscard(TableState s, int seat, KCard t) {
    if (s.vars.length > discardVar + seat) s.vars[discardVar + seat] = t + 1;
  }

  @override
  List<int> finalScores(TableState s) => s.scores;

  @override
  String actionLabel(TAction a, String lang) => switch (a.kind) {
        1 => a.target == 0 ? kt(lang, 'drawStock') : kt(lang, 'takeDiscard'),
        9 => '${kt(lang, 'finish')} ✓',
        _ => '→ ${a.cards.length}',
      };

  @override
  bool isCardPlay(TAction a) => a.kind == 0;

  /// Koç: atılan taştan sonra elde perlere giren taş sayısı; bitirmek en iyisi.
  @override
  double? evalAction(TableState s, TAction a) {
    if (a.kind == 9) return 20;
    if (a.kind != 0 || a.cards.isEmpty) return null;
    final rest = [...s.hands[s.turn]]..remove(a.cards.first);
    return okeyCoverPlan(meanings(s, rest)).$1.toDouble();
  }

  @override
  double get coachScale => 3;

  @override
  TAction quick(TableState s, SeededRandom r) {
    final p = s.turn;
    final h = s.hands[p];
    if (s.vars[0] == 0) {
      if (s.piles[1].isNotEmpty) {
        final t = s.piles[1].last;
        if (okeyMeaning(t, kind(s)) < 0) return const TAction(1, [], 1);
        final before = okeyCoverPlan(meanings(s, h)).$1;
        final after = okeyCoverPlan(meanings(s, [...h, t])).$1;
        if (after > before && !blunder(r)) return const TAction(1, [], 1);
      }
      return const TAction(1, [], 0);
    }
    final m = meanings(s, h);
    final (_, skipped) = okeyCoverPlan(m);
    if (skipped.length <= 1) {
      // Okey atarak bitirmek iki kat: önce okeyle dene.
      final order = [...h.where((t) => okeyMeaning(t, kind(s)) < 0), ...h.where((t) => okeyMeaning(t, kind(s)) >= 0)];
      for (final t in order) {
        final joker = okeyMeaning(t, kind(s)) < 0;
        if ((joker || skipped.isEmpty || t % 52 == skipped.first || (isOkeyFalseJoker(t) && kind(s) == skipped.first)) && _finishKind(s, h, t) > 0) {
          return TAction(9, [t]);
        }
      }
    }
    if (okeyPairCount(m) >= 7) {
      for (final t in h) {
        if (_finishKind(s, h, t) > 0) return TAction(9, [t]);
      }
    }
    // Dışarıda kalanlardan en az komşusu olanı at. Sonraki oyuncunun hemen
    // alabileceği (son attığı taşın komşusu) taştan biraz kaçınılır.
    final nextLast = lastDiscard(s, (p + 1) % seats);
    final nm = nextLast < 0 ? -9 : okeyMeaning(nextLast, kind(s));
    final ranked = <(int, int)>[];
    for (var i = 0; i < h.length; i++) {
      if (m[i] < 0) continue;
      final out = skipped.contains(m[i]);
      var v = okeyKeepScore(m, i) * 4 + (out ? 0 : 1000) + r.nextInt(3);
      if (nm >= 0 && m[i] == nm) v -= 2; // aynısını atmış: işine yaramıyor
      ranked.add((v, i));
    }
    if (ranked.isEmpty) return TAction(0, [h.first]);
    ranked.sort((a, b) => a.$1.compareTo(b.$1));
    final loose = ranked.where((e) => e.$1 < 1000).length;
    final pick = blunder(r) && loose > 1 ? ranked[1 + r.nextInt(math.min(2, loose - 1))].$2 : ranked.first.$2;
    return TAction(0, [h[pick]]);
  }

  @override
  String status(TableState s, String lang) =>
      'Okey: ${okeyName(kind(s))}  ·  ${Strings.tx(lang, 'Deste', 'Stock')}: ${s.piles[0].length}';
}

// ======================================================================
// 101 Okey

/// 101 Okey: 21 taş (başlayan 22). Elini açmak için perlerin toplamı en az
/// 101 olmalı ya da en az beş çift açılmalı. Açan oyuncu yeni per açabilir ve
/// masadaki perlere taş işleyebilir; çiftle açan yalnız çift açar, serilere ve
/// gruplara işleyebilir. Açmamış oyuncu atık taşı alamaz; açmış oyuncu atık
/// taşı ancak aynı el kullanacaksa (per açmak ya da işlemek için) alır. Okey atmak ve masadaki bir pere işlenebilen
/// taşı atmak 101 ceza yazar.
///
/// El sonu (pagat.com/rummy/okey101.html): bitiren -101; açmayan 202; açan
/// elindeki taşların toplamı (çiftle açan iki katı), elde kalan her okey 101.
/// Okey atarak ya da çiftle bitirmek cezaları ikiye katlar (ikisi birden dört
/// kat; açmayana en çok 404). Elden bitme (aynı turda açıp bitirme): bitiren
/// -202, diğerleri 404 (okeyle -404 / 808). Deste biterse: tek el bölümde
/// eldeki taşlar sayılır; maçta yalnız elde kalan okeyler (101) yazılır.
///
/// piles: 0 deste, 1 atık, 2 gösterge, 3 masadaki perler (düz liste), 4+
/// perler (ilk eleman sahibi: [kMeldOwner] + koltuk).
/// vars: 0 aşama, 1 okey türü, 2 açanlar (bit), 3 çiftle açanlar (bit),
/// 4..7 koltukların son attığı taş + 1, 8 atıktan alınıp kullanılması
/// gereken taş + 1, 9 bu turda açanlar (bit), 10..13 oyun içi ceza sayısı,
/// 14 en yüksek seri/grup açılışı, 15 en çok çift açılışı (artan açılış).
///
/// Türkiye'de yaygın ek kurallar (okey-gg.pages.dev/101/rules):
/// - Artan açılış (masa ayarı, varsayılan kapalı): her açılış kendi
///   merdiveninde öncekini geçmeli (120 ile açılmışsa sonraki en az 121; 6
///   çift açılmışsa sonraki en az 7 çift).
/// - Okeyi masadan alma: açmış oyuncu okeyin yerine geçtiği gerçek taşı
///   koyup okeyi eline alır (grupta dört renk tamamlanmalı); okeyi açan
///   oyuncuya 101 ceza yazılır (kendi okeyini alırsa ceza yok).
/// - Deste biterse: kimse açmamışsa el yazılmaz; açan varsa açmayan 202,
///   açan elindeki taş toplamı (okey 101) yazar.
class Okey101Rules extends OkeyRules {
  /// 1, 13'ün ardından gelebilir mi (12-13-1). 101'de hayır (pagat, okey-gg);
  /// yalnız ıstaka dizme yardımcısı Okey için açar.
  final bool wrap;

  /// Artan açılış: null ise masa ayarı ([houseProgressive]). Piyasadaki
  /// yaygın 101 uygulamaları ve pagat sabit 101 / 5 çift kullanır; artan
  /// açılış (okey-gg varsayılanı) ayarlardan açılan bir ev kuralıdır.
  final bool? progressive;
  const Okey101Rules(
      {super.players = 4, super.partners = false, super.skill = 10, super.colorOkey, this.wrap = false, this.progressive});

  /// Ev kuralları: artan açılış, eşli oyun, renkli okey katı.
  @override
  TableRules withHouseRules(Map<String, Object> r) {
    if (r.isEmpty) return this;
    bool b(String k, bool d) => r[k] is bool ? r[k] as bool : d;
    final pairs = b('partners', partners);
    return Okey101Rules(
        players: pairs ? 4 : players,
        partners: pairs,
        skill: skill,
        colorOkey: b('colorOkey', colorOkey),
        wrap: wrap,
        progressive: r['risingOpen'] is bool ? r['risingOpen'] as bool : progressive);
  }

  /// Oyuncunun masa ayarı (çevrimdışı oyunlarda; varsayılan kapalı).
  static bool houseProgressive = false;

  bool get isProgressive => progressive ?? houseProgressive;

  int groupValue(TableState s, List<KCard> g) => okeyGroupValue(meanings(s, g), wrap: wrap);

  static const kMeldOwner = 9000;
  static const _mustVar = 8, _nowVar = 9, _penVar = 10, _maxOpenVar = 14, _maxPairVar = 15;

  /// Açmak için gereken en az per toplamı (artan açılışta öncekinden 1 fazla).
  int openNeed(TableState s) => isProgressive && s.vars.length > _maxOpenVar ? math.max(101, s.vars[_maxOpenVar] + 1) : 101;

  /// Çiftle açmak için gereken en az çift sayısı.
  int pairNeed(TableState s) => isProgressive && s.vars.length > _maxPairVar ? math.max(5, s.vars[_maxPairVar] + 1) : 5;

  @override
  TableRules forDifficulty(int difficulty) => Okey101Rules(
      players: players, partners: partners, skill: difficulty.clamp(1, 10), colorOkey: colorOkey, wrap: wrap, progressive: progressive);

  /// Maç: önceden belirlenen sayıda el (9) oynanır; ceza puanları toplanır,
  /// en az cezası olan kazanır.
  @override
  MatchFormat get matchFormat => const MatchFormat(deals: 9, lowWins: true);

  @override
  TableRules rulesForMatch(int deal, List<List<int>> history) => this;

  /// Oyun içi cezalar (okey ya da işlek taş atmak), 101'in katı.
  int inPlayPenalty(TableState s, int p) => s.vars.length > _penVar + p ? s.vars[_penVar + p] * 101 : 0;

  /// Elin ceza puanları. Deste biter de kimse bitiremezse el sayılmaz;
  /// yalnız elinde okey (joker) tutan, her biri için 101 ceza yazar.
  @override
  List<int> matchPoints(TableState s) => [for (var p = 0; p < seats; p++) -s.scores[p]];

  @override
  String? matchLabel(String lang) => '9 × ${kt(lang, 'deal')}  ·  ${kt(lang, 'least')}';

  static const _labelsMelds = [
    'Masa', 'Table', 'Tisch', 'Mesa', 'Table', 'الطاولة', 'میز', 'שולחן', 'میز', 'Стол', 'Стіл', 'Stół', 'Stůl', 'Masă', 'Asztal', 'Τραπέζι', 'Tavolo', 'Mesa', 'Tafel', 'Bord', 'Bord', 'Bord', 'Pöytä', '場', '테이블', '桌面', 'मेज़', 'টেবিল', 'Meja', 'Meja', 'โต๊ะ', 'Bàn', 'Mesa',
  ];

  @override
  List<PileView> get pileViews => const [
        PileView('Deste', 'Stock', faceUp: false),
        PileView('Atık', 'Discard'),
        PileView('Gösterge', 'Indicator', labels: OkeyRules._labelsIndicator),
        PileView('Masa', 'Table', spread: true, maxShown: 60, labels: _labelsMelds),
      ];

  @override
  TableState deal(List<KCard> shuffled, int dealer) {
    final deck = List.of(shuffled);
    var ind = deck.removeLast();
    while (isOkeyFalseJoker(ind)) {
      deck.insert(0, ind);
      ind = deck.removeLast();
    }
    final starter = (dealer + 1) % seats;
    final hands = [for (var p = 0; p < seats; p++) <KCard>[]];
    for (var p = 0; p < seats; p++) {
      for (var k = 0; k < 21; k++) {
        hands[p].add(deck.removeLast());
      }
    }
    hands[starter].add(deck.removeLast());
    final s = TableState(seats: seats, hands: hands, piles: [deck, [], [ind], []], turn: starter, vars: List.filled(16, 0));
    s.vars[1] = okeyKindFrom(ind);
    s.vars[0] = 1;
    for (final h in hands) {
      _sort(s, h);
    }
    return s;
  }

  /// Koç: atıştan sonra elde kalanla kurulabilecek per değeri (açtıysa
  /// elde kalan yükün eksisi); oyun içi cezalı atış (okey ya da işlek taş)
  /// 101 düşer.
  @override
  double? evalAction(TableState s, TAction a) {
    if (a.kind != 0 || a.cards.isEmpty) return null;
    final t = a.cards.first;
    final rest = [...s.hands[s.turn]]..remove(t);
    final p = s.turn;
    final base = opened(s, p)
        ? -[for (final x in rest) okeyMeaning(x, kind(s)) < 0 ? 0 : value(s, x)].fold<int>(0, (x, y) => x + y).toDouble()
        : bestGroups(s, rest).$2.toDouble();
    return base - (discardPenalty(s, t) ? 101 : 0);
  }

  @override
  double get coachScale => 20;

  bool opened(TableState s, int p) => (s.vars[2] >> p) & 1 == 1;
  bool pairOpened(TableState s, int p) => (s.vars[3] >> p) & 1 == 1;

  /// Masadaki perler (sahip işareti olmadan).
  List<List<KCard>> melds(TableState s) =>
      [for (var i = 4; i < s.piles.length; i++) s.piles[i].where((t) => t < kMeldOwner).toList()];

  /// Perin sahibi (açan koltuk); bilinmiyorsa -1.
  int meldOwner(TableState s, int i) {
    final p = s.piles[4 + i];
    return p.isNotEmpty && p.first >= kMeldOwner ? p.first - kMeldOwner : -1;
  }

  /// Atıktan alınıp bu el kullanılması gereken taş (yoksa -1).
  int mustUse(TableState s) => s.vars.length > _mustVar ? s.vars[_mustVar] - 1 : -1;

  int value(TableState s, KCard t) {
    final m = okeyMeaning(t, kind(s));
    return m < 0 ? 101 : m % 13 + 1;
  }

  /// Eldeki aday gruplar (set ve seriler, jokerle).
  List<List<KCard>> candidates(TableState s, List<KCard> hand) {
    final k = kind(s);
    final wild = [for (final t in hand) if (okeyMeaning(t, k) < 0) t];
    final byMeaning = <int, List<KCard>>{};
    for (final t in hand) {
      final m = okeyMeaning(t, k);
      if (m >= 0) byMeaning.putIfAbsent(m, () => []).add(t);
    }
    final out = <List<KCard>>[];
    for (var n = 0; n < 13; n++) {
      final cols = [for (var c = 0; c < 4; c++) if (byMeaning.containsKey(c * 13 + n)) byMeaning[c * 13 + n]!.first];
      for (var mask = 1; mask < 1 << cols.length; mask++) {
        final pick = [for (var i = 0; i < cols.length; i++) if ((mask >> i) & 1 == 1) cols[i]];
        for (var u = 0; u <= wild.length && pick.length + u <= 4; u++) {
          if (pick.length + u >= 3) out.add([...pick, ...wild.take(u)]);
        }
      }
    }
    for (var c = 0; c < 4; c++) {
      for (var st = 0; st <= 11; st++) {
        for (var e = st + 2; e <= (wrap ? 13 : 12); e++) {
          if (st == 0 && e == 13) continue;
          final g = <KCard>[];
          var wu = 0, nat = 0;
          for (var p = st; p <= e; p++) {
            final t = byMeaning[c * 13 + p % 13];
            if (t != null) {
              g.add(t.first);
              nat++;
            } else {
              wu++;
            }
          }
          if (nat == 0 || wu > wild.length) continue;
          if (wu > 0 && (byMeaning[c * 13 + st % 13] == null || byMeaning[c * 13 + e % 13] == null)) continue;
          out.add([...g, ...wild.take(wu)]);
        }
      }
    }
    return out.where((g) => groupValue(s, g) > 0).toList();
  }

  /// Birbirine değmeyen grupların en değerli seçimi.
  (List<List<KCard>>, int) bestGroups(TableState s, List<KCard> hand) {
    final cands = candidates(s, hand)..sort((a, b) => b.length.compareTo(a.length));
    final vals = [for (final g in cands) groupValue(s, g)];
    var best = <List<KCard>>[];
    var bestV = 0;
    final cur = <List<KCard>>[];
    final used = <KCard>{};
    var steps = 0;
    void go(int i, int v) {
      if (++steps > 15000) return;
      if (v > bestV) {
        bestV = v;
        best = List.of(cur);
      }
      for (var k = i; k < cands.length; k++) {
        final g = cands[k];
        if (g.any(used.contains)) continue;
        used.addAll(g);
        cur.add(g);
        go(k + 1, v + vals[k]);
        cur.removeLast();
        used.removeAll(g);
      }
    }

    go(0, 0);
    return (best, bestV);
  }

  /// [must] taşını içeren en değerli açılış (taş başa alınır ki adaylar onu
  /// seçsin). Eli tümüyle bitiren açılışlar sayılmaz (bir taş atılmalı).
  (List<List<KCard>>, int) openPlan(TableState s, List<KCard> hand, {KCard? must}) {
    if (must == null) return bestGroups(s, hand);
    final h = [must, ...hand.where((t) => t != must)];
    var best = <List<KCard>>[];
    var bestV = 0;
    for (final g in candidates(s, h)) {
      if (!g.contains(must)) continue;
      final rest = [...h]..removeWhere(g.contains);
      final (gs, v) = bestGroups(s, rest);
      final total = v + groupValue(s, g);
      if (total > bestV) {
        bestV = total;
        best = [g, ...gs];
      }
    }
    return (best, bestV);
  }

  /// Eldeki çiftler: aynı iki taş ya da tek taş + okey. [must] (atıktan
  /// alınan taş) tek kalırsa okeyle ilk o eşlenir.
  List<List<KCard>> pairsIn(TableState s, List<KCard> hand, {KCard? must}) {
    final k = kind(s);
    final wild = [for (final t in hand) if (okeyMeaning(t, k) < 0) t];
    final by = <int, List<KCard>>{};
    for (final t in hand) {
      final m = okeyMeaning(t, k);
      if (m >= 0) by.putIfAbsent(m, () => []).add(t);
    }
    final out = <List<KCard>>[];
    final singles = <KCard>[];
    for (final l in by.values) {
      for (var i = 0; i + 1 < l.length; i += 2) {
        out.add([l[i], l[i + 1]]);
      }
      if (l.length.isOdd) singles.add(l.last);
    }
    singles.sort((a, b) => value(s, b).compareTo(value(s, a)));
    if (must != null && singles.remove(must)) singles.insert(0, must);
    for (var i = 0; i < wild.length && i < singles.length; i++) {
      out.add([singles[i], wild[i]]);
    }
    return out;
  }

  /// Taş masadaki (çift olmayan) bir pere işlenebilir mi.
  bool canAddToTable(TableState s, KCard t) {
    for (final m in melds(s)) {
      if (m.length > 2 && groupValue(s, [...m, t]) > 0) return true;
    }
    return false;
  }

  /// Atıktaki taş alınabilir mi: aynı el kullanılabilmeli.
  bool canTake(TableState s, int p) {
    if (s.piles[1].isEmpty) return false;
    final t = s.piles[1].last;
    final h = s.hands[p];
    final after = [t, ...h];
    if (opened(s, p)) {
      if (canAddToTable(s, t)) return true;
      if (pairOpened(s, p)) {
        return pairsIn(s, after, must: t).any((g) => g.contains(t) && g.length < after.length);
      }
      return candidates(s, after).any((g) => g.contains(t) && g.length < after.length);
    }
    // Açmamış oyuncu atık taşı ancak aynı el onunla açacaksa alır (pagat;
    // taşın değeri 101'e ya da beş çifte sayılır).
    final (gs, v) = openPlan(s, after, must: t);
    if (v >= openNeed(s) && gs.fold<int>(0, (a, g) => a + g.length) < after.length) return true;
    final ps = pairsIn(s, after, must: t);
    return ps.length >= pairNeed(s) && ps.length * 2 < after.length && ps.any((g) => g.contains(t));
  }

  static const _sep = -1;

  @override
  List<TAction> legalActions(TableState s) {
    if (s.over) return const [];
    final p = s.turn;
    final h = s.hands[p];
    if (s.vars[0] == 0) {
      return [
        const TAction(1, [], 0),
        if (canTake(s, p)) const TAction(1, [], 1),
      ];
    }
    final must = mustUse(s);
    final out = <TAction>[];
    if (!opened(s, p)) {
      final (gs, v) = openPlan(s, h, must: must >= 0 ? must : null);
      if (v >= openNeed(s) && gs.fold<int>(0, (a, g) => a + g.length) < h.length) {
        out.add(TAction(5, [for (final g in gs) ...[...g, _sep]]));
      }
      final ps = pairsIn(s, h, must: must >= 0 ? must : null);
      if (ps.length >= pairNeed(s) && ps.length * 2 < h.length && (must < 0 || ps.any((g) => g.contains(must)))) {
        out.add(TAction(6, [for (final g in ps) ...[...g, _sep]]));
      }
    } else {
      final rest = h.length;
      final hh = must >= 0 ? [must, ...h.where((t) => t != must)] : h;
      for (final g in pairOpened(s, p) ? pairsIn(s, hh, must: must >= 0 ? must : null) : candidates(s, hh)) {
        if (g.length < rest && (must < 0 || g.contains(must))) out.add(TAction(2, g));
      }
      final ms = melds(s);
      final seen = <String>{};
      for (final t in h) {
        if (h.length <= 1) break;
        if (must >= 0 && t != must) continue;
        for (var i = 0; i < ms.length; i++) {
          if (ms[i].length == 2) continue; // çiftlere işlenmez
          if (groupValue(s, [...ms[i], t]) > 0 && seen.add('${okeyMeaning(t, kind(s))}/$i')) out.add(TAction(3, [t], i));
        }
      }
      // Okeyi masadan al: yerine geçtiği gerçek taşı koy.
      final seenJ = <String>{};
      for (final t in h) {
        final m = okeyMeaning(t, kind(s));
        if (m < 0 || (must >= 0 && t != must)) continue;
        for (var i = 0; i < ms.length; i++) {
          if (jokerTargets(s, ms[i]).contains(m) && seenJ.add('$m/$i')) out.add(TAction(4, [t], i));
        }
      }
    }
    if (must >= 0 && out.isNotEmpty) return out;
    final seen = <int>{};
    for (final t in h) {
      final key = isOkeyFalseJoker(t) ? 200 : t % 52;
      if (seen.add(key)) out.add(TAction(0, [t]));
    }
    return out;
  }

  List<List<KCard>> _split(List<KCard> cards) {
    final out = <List<KCard>>[];
    var cur = <KCard>[];
    for (final c in cards) {
      if (c == _sep) {
        out.add(cur);
        cur = [];
      } else {
        cur.add(c);
      }
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  /// Masadaki perde okeylerin yerine geçtiği taş anlamları (okey alma için).
  /// Grupta okey ancak dört renk tamamlanınca alınır (tek okeyli 4'lü grup);
  /// seride okeyin konumundaki taş.
  List<int> jokerTargets(TableState s, List<KCard> meld) {
    if (meld.length < 3) return const [];
    final k = kind(s);
    final ms = [for (final t in meld) okeyMeaning(t, k)];
    final nat = ms.where((m) => m >= 0).toList();
    if (nat.length == ms.length || nat.isEmpty) return const [];
    final isSet = nat.every((m) => m % 13 == nat.first % 13) && nat.map((m) => m ~/ 13).toSet().length == nat.length && meld.length <= 4;
    if (isSet) {
      if (meld.length != 4 || nat.length != 3) return const [];
      final c = [0, 1, 2, 3].firstWhere((c) => !nat.any((m) => m ~/ 13 == c));
      return [c * 13 + nat.first % 13];
    }
    final ordered = okeyMeldOrder(meld, k, wrap: wrap);
    final fi = ordered.indexWhere((t) => okeyMeaning(t, k) >= 0);
    final m0 = okeyMeaning(ordered[fi], k);
    final out = <int>[];
    for (var j = 0; j < ordered.length; j++) {
      if (okeyMeaning(ordered[j], k) >= 0) continue;
      final n = m0 % 13 + (j - fi);
      out.add(n < 0 || n > 12 ? -99 : (m0 ~/ 13) * 13 + n);
    }
    return out;
  }

  /// Açılışın grupları (düğme ve önizleme için).
  List<List<KCard>> openGroups(TAction a) => _split(a.cards);

  void _refresh(TableState s) {
    s.piles[3]
      ..clear()
      ..addAll([for (final m in melds(s)) ...m]);
  }

  void _used(TableState s, List<KCard> tiles) {
    final must = mustUse(s);
    if (must >= 0 && tiles.contains(must)) s.vars[_mustVar] = 0;
  }

  @override
  void apply(TableState s, TAction a) {
    final p = s.turn;
    final h = s.hands[p];
    s.lastSeat = p;
    s.last = a;
    switch (a.kind) {
      case 1:
        if (a.target == 1 && s.piles[1].isNotEmpty) {
          final t = s.piles[1].removeLast();
          h.add(t);
          _setDiscard(s, (p - 1 + seats) % seats, -1);
          if (s.vars.length > _mustVar) s.vars[_mustVar] = t + 1;
        } else {
          if (s.piles[0].isEmpty) {
            _end(s, -1, false);
            return;
          }
          h.add(s.piles[0].removeLast());
        }
        _sort(s, h);
        s.vars[0] = 1;
        return;
      case 5 || 6:
        for (final g in _split(a.cards)) {
          for (final t in g) {
            h.remove(t);
          }
          s.piles.add([kMeldOwner + p, ...g]);
          _used(s, g);
        }
        s.vars[2] |= 1 << p;
        if (a.kind == 6) s.vars[3] |= 1 << p;
        if (s.vars.length > _maxPairVar) {
          final gs = _split(a.cards);
          if (a.kind == 6) {
            s.vars[_maxPairVar] = math.max(s.vars[_maxPairVar], gs.length);
          } else {
            s.vars[_maxOpenVar] = math.max(s.vars[_maxOpenVar], gs.fold<int>(0, (v, g) => v + groupValue(s, g)));
          }
        }
        if (s.vars.length > _nowVar) s.vars[_nowVar] |= 1 << p;
        _refresh(s);
      case 2:
        for (final t in a.cards) {
          h.remove(t);
        }
        s.piles.add([kMeldOwner + p, ...a.cards]);
        _used(s, a.cards);
        _refresh(s);
      case 3:
        h.remove(a.cards.first);
        s.piles[4 + a.target].add(a.cards.first);
        _used(s, a.cards);
        _refresh(s);
      case 4:
        final t = a.cards.first;
        final m = okeyMeaning(t, kind(s));
        final pile = s.piles[4 + a.target];
        final meld = pile.where((x) => x < kMeldOwner).toList();
        final ordered = okeyMeldOrder(meld, kind(s), wrap: wrap);
        final targets = jokerTargets(s, meld);
        // Hangi okeyin yerine konduğu: gösterim sırasındaki okeylerden hedefi tutan.
        var joker = -1, ti = 0;
        for (final x in ordered) {
          if (okeyMeaning(x, kind(s)) >= 0) continue;
          if (ti < targets.length && targets[ti] == m) {
            joker = x;
            break;
          }
          ti++;
        }
        if (joker < 0) joker = meld.firstWhere((x) => okeyMeaning(x, kind(s)) < 0);
        h.remove(t);
        pile[pile.indexOf(joker)] = t;
        h.add(joker);
        _sort(s, h);
        final owner = meldOwner(s, a.target);
        if (owner >= 0 && owner != p && s.vars.length > _penVar + owner) s.vars[_penVar + owner]++;
        _used(s, a.cards);
        _refresh(s);
      default:
        final t = a.cards.first;
        h.remove(t);
        s.piles[1].add(t);
        _setDiscard(s, p, t);
        final okeyOut = okeyMeaning(t, kind(s)) < 0;
        if (h.isEmpty) {
          _end(s, p, okeyOut);
          return;
        }
        // Okey ya da işlek taş atmak: 101 ceza.
        if ((okeyOut || canAddToTable(s, t)) && s.vars.length > _penVar + p) s.vars[_penVar + p]++;
        if (s.vars.length > _nowVar) s.vars[_nowVar] &= ~(1 << p);
        s.vars[0] = 0;
        s.turn = (p + 1) % seats;
    }
  }

  /// Bu atış oyun içi ceza yazar mı (son taş değilse okey ya da işlek taş).
  bool discardPenalty(TableState s, KCard t) =>
      s.hands[s.turn].length > 1 && (okeyMeaning(t, kind(s)) < 0 || canAddToTable(s, t));

  /// Ceza ayrıntısı: elde kalan taş toplamı (okeysiz), elde kalan okey sayısı.
  (int, int) handLoad(TableState s, int p) {
    var sum = 0, jokers = 0;
    for (final t in s.hands[p]) {
      if (okeyMeaning(t, kind(s)) < 0) {
        jokers++;
      } else {
        sum += value(s, t);
      }
    }
    return (sum, jokers);
  }

  bool _ownMeldsOneColour(TableState s, int p) {
    final tiles = <KCard>[];
    final ms = melds(s);
    for (var i = 0; i < ms.length; i++) {
      if (meldOwner(s, i) == p) tiles.addAll(ms[i]);
    }
    return tiles.isNotEmpty && oneColour(s, tiles);
  }

  void _end(TableState s, int winner, bool okeyOut) {
    s.over = true;
    if (winner < 0 && s.vars[2] == 0) {
      // Deste bitti, kimse açmadı: el yazılmaz (yalnız oyun içi cezalar).
      for (var p = 0; p < seats; p++) {
        s.scores[p] = -inPlayPenalty(s, p);
      }
      if (partners) {
        for (var p = 0; p < 2; p++) {
          s.scores[p] = s.scores[p + 2] = s.scores[p] + s.scores[p + 2];
        }
      }
      return;
    }
    final pairWin = winner >= 0 && pairOpened(s, winner);
    // Elden bitme: aynı turda açıp bitirmek, başka kimse açmamışken (pagat).
    final elden = winner >= 0 && s.vars.length > _nowVar && (s.vars[_nowVar] >> winner) & 1 == 1 && s.vars[2] == 1 << winner;
    // Renkli okey katı (ev kuralı): bitirenin açtığı bütün perler tek renk.
    final flush = colorOkey && winner >= 0 && !pairWin && _ownMeldsOneColour(s, winner);
    final mult = (okeyOut ? 2 : 1) * (pairWin ? 2 : 1) * (flush ? 2 : 1);
    for (var p = 0; p < seats; p++) {
      int pen;
      if (partners && winner >= 0 && p == (winner + 2) % seats) {
        // Eşli 101: bitirenin eşi bu el ceza da ödül de yazmaz
        // (okey-gg.pages.dev/101/scoring, "Duo"); oyun içi cezaları kalır.
        pen = 0;
      } else if (p == winner) {
        pen = elden ? -202 * (okeyOut ? 2 : 1) : -101 * mult;
      } else if (elden) {
        pen = 404 * (okeyOut ? 2 : 1);
      } else if (!opened(s, p)) {
        pen = 202 * math.min(mult, 2);
      } else {
        final (sum, jokers) = handLoad(s, p);
        pen = sum * (pairOpened(s, p) ? 2 : 1) * mult + 101 * jokers;
      }
      s.scores[p] = -(pen + inPlayPenalty(s, p));
    }
    if (partners) {
      for (var p = 0; p < 2; p++) {
        final team = s.scores[p] + s.scores[p + 2];
        s.scores[p] = s.scores[p + 2] = team;
      }
    }
  }

  @override
  String actionLabel(TAction a, String lang) => switch (a.kind) {
        1 => a.target == 0 ? kt(lang, 'drawStock') : kt(lang, 'takeDiscard'),
        5 => '${kt(lang, 'openHand')} ✓',
        6 => '${kt(lang, 'openHand')}: ${kt(lang, 'pairs')}',
        2 => '+ ${a.cards.length}',
        3 => '→ ${a.target + 1}',
        4 => '★ ${a.target + 1}',
        _ => '→',
      };

  @override
  TAction quick(TableState s, SeededRandom r) {
    final p = s.turn;
    final h = s.hands[p];
    final open = opened(s, p);
    final l = legalActions(s);
    if (s.vars[0] == 0) {
      // Atık yalnız hemen kullanılabiliyorsa alınabilir: işe yarıyorsa al.
      if (l.any((a) => a.kind == 1 && a.target == 1) && !blunder(r)) return const TAction(1, [], 1);
      return const TAction(1, [], 0);
    }
    if (mustUse(s) >= 0) {
      for (final k in [5, 6, 2, 4, 3]) {
        final use = l.where((a) => a.kind == k).toList()..sort((a, b) => b.cards.length.compareTo(a.cards.length));
        if (use.isNotEmpty) return use.first;
      }
    }
    final stock = s.piles[0].length;
    if (!open) {
      final o5 = l.where((a) => a.kind == 5);
      if (o5.isNotEmpty) return o5.first;
      // Çiftle açmak cezayı ikiye katlar: yalnız çiftler gerçekten güçlüyse.
      // Okeyle tamamlanan çiftler sayılır ama okeyi harcar; seriyle açmaya
      // yakınsa beklenir.
      final o6 = l.where((a) => a.kind == 6);
      if (o6.isNotEmpty) {
        final ps = pairsIn(s, h);
        final natural = ps.where((g) => g.every((t) => okeyMeaning(t, kind(s)) >= 0)).length;
        final setV = bestGroups(s, h).$2;
        if (natural >= 5 || (ps.length >= 6 && natural >= 4 && setV < 70) || (ps.length >= 5 && stock <= 6 && setV < 90)) return o6.first;
      }
    } else {
      final lay = l.where((a) => a.kind == 2).toList()..sort((a, b) => b.cards.length.compareTo(a.cards.length));
      if (lay.isNotEmpty) return lay.first;
      // Okeyi masadan almak: elde esnek bir taş (cezası okeyi açana).
      final take = l.where((a) => a.kind == 4).toList();
      if (take.isNotEmpty) return take.first;
      bool joker(TAction a) => okeyMeaning(a.cards.first, kind(s)) < 0;
      final add = l.where((a) => a.kind == 3 && !joker(a)).toList();
      if (add.isNotEmpty) return add.first;
      // Okeyi masaya ancak elde işe yaramıyorsa ve oyun sonu yaklaşırken işle;
      // son iki taşta okey atarak bitirmek daha değerlidir.
      final addJ = l.where((a) => a.kind == 3 && joker(a)).toList();
      if (addJ.isNotEmpty && h.length > 2 && stock < 8) return addJ.first;
    }
    if (h.length == 1) return TAction(0, [h.first]);
    final m = meanings(s, h);
    final skipped = pairOpened(s, p) ? const <int>[] : okeyCoverPlan(m).$2;
    final pairsMode = pairOpened(s, p) || (!open && pairsIn(s, h).length >= 5);
    final ranked = <(int, int)>[];
    final seen = <int>{};
    for (var i = 0; i < h.length; i++) {
      if (m[i] < 0) continue; // okey elde kalır (atmak 101 ceza)
      if (!seen.add(isOkeyFalseJoker(h[i]) ? 200 : h[i] % 52)) continue;
      final out = skipped.contains(m[i]);
      final pairOf = m.where((x) => x == m[i]).length >= 2;
      // Açmadan önce yüksek taşlar 101'e ulaşmak için değerlidir: dışarıda
      // kalan düşük taşları at. Açtıktan sonra ceza için yüksek taşları at.
      final vScore = open ? -value(s, h[i]) * 3 : value(s, h[i]) * 2;
      var v = (pairsMode ? (pairOf ? 1000 : 0) : okeyKeepScore(m, i) * 4 + (out ? 0 : 400)) + vScore + r.nextInt(3);
      if (canAddToTable(s, h[i])) v += 5000; // işlek taş atmak 101 ceza
      ranked.add((v, i));
    }
    if (ranked.isEmpty) return TAction(0, [h.first]);
    ranked.sort((a, b) => a.$1.compareTo(b.$1));
    final loose = ranked.where((e) => e.$1 < ranked.first.$1 + 400).length;
    final pick = blunder(r) && loose > 1 ? ranked[1 + r.nextInt(math.min(2, loose - 1))].$2 : ranked.first.$2;
    return TAction(0, [h[pick]]);
  }

  @override
  String status(TableState s, String lang) {
    final need = opened(s, 0) ? '✓' : '${openNeed(s)}+';
    return 'Okey: ${okeyName(kind(s))}  ·  ${kt(lang, 'need')}: $need  ·  ${Strings.tx(lang, 'Deste', 'Stock')}: ${s.piles[0].length}';
  }
}

// ======================================================================
// Istaka dizme (Seri diz / Çift diz)

/// Eli istakada dizmek için gruplara ayırır: [pairs] ise çiftler, değilse
/// en çok taşı kapsayan per (seri ve grup) seçimi. Dönen: perler ve dışarıda
/// kalan taşlar (renk ve sayıya göre sıralı, okeyler en sonda).
(List<List<KCard>>, List<KCard>) okeyArrange(List<KCard> hand, int okeyKind, {bool pairs = false, bool wrap = true}) {
  final rules = Okey101Rules(wrap: wrap);
  final s = TableState(seats: 1, hands: [<KCard>[]], piles: [<KCard>[]], vars: [0, okeyKind, 0, 0, 0, 0, 0, 0]);
  int m(KCard t) => okeyMeaning(t, okeyKind);
  int order(KCard t) => m(t) < 0 ? 999 : m(t);
  List<KCard> sorted(Iterable<KCard> l) => l.toList()..sort((a, b) => order(a).compareTo(order(b)));
  if (pairs) {
    final ps = rules.pairsIn(s, hand);
    final used = {for (final p in ps) ...p};
    return (ps, sorted(hand.where((t) => !used.contains(t))));
  }
  final cands = rules.candidates(s, hand)..sort((a, b) => b.length.compareTo(a.length));
  var best = <List<KCard>>[];
  var bestV = 0;
  final cur = <List<KCard>>[];
  final used = <KCard>{};
  var steps = 0;
  void go(int i, int v) {
    if (++steps > 6000) return;
    if (v > bestV) {
      bestV = v;
      best = List.of(cur);
    }
    for (var k = i; k < cands.length; k++) {
      final g = cands[k];
      if (g.any(used.contains)) continue;
      used.addAll(g);
      cur.add(g);
      // Okey kullanmayan per biraz öne alınır (okey esnek kalsın).
      go(k + 1, v + g.length * 10 - g.where((t) => m(t) < 0).length);
      cur.removeLast();
      used.removeAll(g);
    }
  }

  go(0, 0);
  final groups = [for (final g in best) okeyMeldOrder(g, okeyKind, wrap: wrap)];
  final inGroups = {for (final g in groups) ...g};
  return (groups, sorted(hand.where((t) => !inGroups.contains(t))));
}

/// Bir perin gösterim sırası: seride sayılar sırayla (okeyler boşluklara),
/// grupta renk sırasıyla.
List<KCard> okeyMeldOrder(List<KCard> g, int okeyKind, {bool wrap = true}) {
  int m(KCard t) => okeyMeaning(t, okeyKind);
  final nat = g.where((t) => m(t) >= 0).toList();
  final wild = g.where((t) => m(t) < 0).toList();
  if (nat.isEmpty) return List.of(g);
  final isSet = nat.every((t) => m(t) % 13 == m(nat.first) % 13) && nat.map((t) => m(t) ~/ 13).toSet().length == nat.length && g.length <= 4;
  if (isSet) return [...nat..sort((a, b) => m(a).compareTo(m(b))), ...wild];
  // Seri: 1 düşük konumda seriye sığmıyorsa (12-13-1) sona (14) konur.
  final lowPos = [for (final t in nat) m(t) % 13];
  final hasHigh = wrap && lowPos.contains(0) && lowPos.reduce(math.max) - lowPos.reduce(math.min) + 1 > g.length;
  int pos(KCard t) => m(t) % 13 == 0 && hasHigh ? 13 : m(t) % 13;
  nat.sort((a, b) => pos(a).compareTo(pos(b)));
  final out = <KCard>[];
  var w = 0;
  for (var i = 0; i < nat.length; i++) {
    if (i > 0) {
      for (var gap = pos(nat[i]) - pos(nat[i - 1]) - 1; gap > 0 && w < wild.length; gap--) {
        out.add(wild[w++]);
      }
    }
    out.add(nat[i]);
  }
  // Artan okeyler: önce sona, 13'ü aşacaksa başa.
  var end = pos(nat.last);
  while (w < wild.length) {
    if (end < 13) {
      out.add(wild[w++]);
      end++;
    } else {
      out.insert(0, wild[w++]);
    }
  }
  return out;
}
