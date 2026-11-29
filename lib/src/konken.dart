import 'package:studio_core/core/rng.dart';
import 'package:studio_core/core/strings.dart';

import 'cards.dart';
import 'kart_texts.dart';
import 'rummy.dart' show kMeldsLabel;
import 'table_engine.dart';
import 'table_games2.dart' show rankName;

/// Konken (Türkiye'de yaygın uygulama; okeydeyim.net, oyunmu.com, derszamani
/// Konken sayfaları): iki deste + iki joker, dörder oyuncuya onar kart, oyun
/// sağa (saat yönünün tersine) döner. Desteden ya da atıktan bir kart çekilir,
/// sonra bir kart atılır. İlk açılışta perlerin toplamı en az [openMin]
/// (çoğunluk 40) olmalı; açan oyuncu sonraki turlarda yeni per açar ve
/// masadaki perlere işler. Per: aynı değerde farklı renkten 3–4 kart ya da
/// aynı renkten en az 3 ardışık kart (As başta ya da sonda); joker eksik
/// kartın yerine geçer (perde en az iki gerçek kart). Atıktan alınan kart aynı
/// turda kullanılmalıdır. Elini ilk bitiren eli kazanır; diğerlerinin elinde
/// kalan kartlar ceza yazar (As 11, resimli 10, joker [jokerPenalty], diğerleri
/// sayısı). Hiç açmadan tek turda bütün elini açıp biten "konken" yapar:
/// diğerlerinin cezası ikiye katlanır. Cezası [limit]'e ilk varan maçı
/// kaybeder; en az cezalı kazanır.
///
/// Masadaki jokeri alma ([jokerSwap], varsayılan açık): açmış oyuncu, masadaki
/// bir perde jokerin yerine geçtiği gerçek kartı (seride aynı renk ve sıradaki
/// değer, kütte eksik renklerden biri) koyup jokeri eline alır; alınan joker
/// aynı turda yeni bir perde ya da masadaki bir pere işlenerek kullanılmalıdır
/// (atılamaz). Kullanılamayacaksa değişim önerilmez.
///
/// Ev kuralları seçenektir: [openMin] (40/51), [jokers] (2/4), [handSize]
/// (10/13/14), [jokerPenalty] (25/15), [konkenDouble], [jokerSwap].
class KonkenRules extends TableRules {
  final int players;
  final int handSize;
  final int jokers;
  final int openMin;
  final int jokerPenalty;
  final bool konkenDouble;
  final bool jokerSwap;
  final int limit;
  const KonkenRules({
    this.jokerSwap = true,
    this.players = 4,
    this.handSize = 10,
    this.jokers = 2,
    this.openMin = 40,
    this.jokerPenalty = 25,
    this.konkenDouble = true,
    this.limit = 500,
  });

  /// Oyuncunun seçtiği ev kuralları (oyun içi ayar ekranı): açılış eşiği,
  /// joker sayısı, eldeki kart, joker cezası, konken katı, masadan joker alma.
  @override
  TableRules withHouseRules(Map<String, Object> r) {
    if (r.isEmpty) return this;
    int i(String k, int d, int lo, int hi) {
      final v = r[k];
      return v is int && v >= lo && v <= hi ? v : d;
    }

    bool b(String k, bool d) => r[k] is bool ? r[k] as bool : d;
    return KonkenRules(
      jokerSwap: b('jokerSwap', jokerSwap),
      players: players,
      handSize: i('handSize', handSize, 7, 14),
      jokers: i('jokers', jokers, 0, 4),
      openMin: i('openMin', openMin, 0, 120),
      jokerPenalty: i('jokerPenalty', jokerPenalty, 0, 50),
      konkenDouble: b('konkenDouble', konkenDouble),
      limit: limit,
    );
  }

  @override
  bool get counterClockwise => true;

  @override
  int get seats => players;

  @override
  List<KCard> deck() => [...buildDeck(decks: 2), for (var j = 0; j < jokers; j++) kKonkenJoker + j];

  @override
  MatchFormat get matchFormat => MatchFormat(target: limit, lowWins: true);

  @override
  List<int> matchPoints(TableState s) => [for (final x in finalScores(s)) x < 0 ? -x : 0];

  // piles: 0 deste, 1 atık, 2 masadaki perler (gösterim), 3+ perler.
  // vars: 0 aşama (0 çek, 1 oyna), 1 açmış oyuncular (bit), 2 karıştırma
  // sayısı, 3 bu turda atıktan alınan kart + 1, 4 bu turun başında açmış mıydı,
  // 5 konken yapıldı mı.
  @override
  List<PileView> get pileViews => const [
        PileView('Deste', 'Stock', faceUp: false),
        PileView('Atık', 'Discard'),
        PileView('Perler', 'Melds', spread: true, maxShown: 40, labels: kMeldsLabel),
      ];

  // ---------------------------------------------------------------- değerler

  /// Ceza değeri (elde kalan kart).
  int penalty(KCard c) {
    if (isJokerCard(c)) return jokerPenalty;
    final r = rankOf(c);
    return r == 1 ? 11 : (r > 10 ? 10 : r);
  }

  static int _pts(int rank) => rank == 1 || rank == 14 ? 11 : (rank > 10 ? 10 : rank);

  /// Perin açılış değeri (joker yerine geçtiği kartın değerini alır; seride
  /// başta As 1, sonda As 11); geçersizse -1.
  static int meldValue(List<KCard> m) {
    if (m.length < 3) return -1;
    final nat = m.where((c) => !isJokerCard(c)).toList();
    final j = m.length - nat.length;
    if (nat.length < 2) return -1;
    // Küt (aynı değer, farklı renk).
    final r0 = rankOf(nat.first);
    if (nat.every((c) => rankOf(c) == r0)) {
      final suits = {for (final c in nat) suitOf(c)};
      if (suits.length == nat.length && m.length <= 4) return _pts(r0) * m.length;
      return -1;
    }
    // Seri (aynı renk, ardışık; joker boşluğu doldurur ya da uzatır).
    final su = suitOf(nat.first);
    if (nat.any((c) => suitOf(c) != su)) return -1;
    var best = -1;
    for (final aceHigh in const [false, true]) {
      final rs = [for (final c in nat) rankOf(c) == 1 && aceHigh ? 14 : rankOf(c)]..sort();
      var dup = false;
      for (var i = 1; i < rs.length; i++) {
        if (rs[i] == rs[i - 1]) dup = true;
      }
      if (dup) continue;
      final lo = aceHigh ? 2 : 1, hi = aceHigh ? 14 : 13;
      final span = rs.last - rs.first + 1;
      final gaps = span - rs.length;
      if (gaps > j) continue;
      var extra = j - gaps;
      final up = (hi - rs.last).clamp(0, extra);
      extra -= up;
      final down = (rs.first - lo).clamp(0, extra);
      extra -= down;
      if (extra > 0) continue;
      var v = 0;
      for (var r = rs.first - down; r <= rs.last + up; r++) {
        v += r == 1 ? 1 : _pts(r);
      }
      if (v > best) best = v;
    }
    return best;
  }

  static bool isMeld(List<KCard> m) => meldValue(m) >= 0;

  /// Eldeki perler: jokersiz küt/seriler, ayrıca iki gerçek kart + joker.
  List<List<KCard>> melds(List<KCard> hand) {
    final out = <List<KCard>>[];
    final nat = hand.where((c) => !isJokerCard(c)).toList();
    final js = hand.where(isJokerCard).toList();
    // Küt: değer başına renk başına bir kart.
    final byRank = <int, Map<int, KCard>>{};
    for (final c in nat) {
      byRank.putIfAbsent(rankOf(c), () => {}).putIfAbsent(suitOf(c), () => c);
    }
    for (final g in byRank.values) {
      final u = g.values.toList();
      if (u.length >= 3) {
        out.add(List.of(u));
        if (u.length == 4) {
          for (var skip = 0; skip < 4; skip++) {
            out.add([for (var i = 0; i < 4; i++) if (i != skip) u[i]]);
          }
        }
      }
      if (js.isNotEmpty) {
        for (var a = 0; a < u.length; a++) {
          for (var b = a + 1; b < u.length; b++) {
            out.add([u[a], u[b], js.first]);
          }
        }
        if (u.length == 3) out.add([...u, js.first]);
      }
    }
    // Seri: renk başına değer başına bir kart (As iki uçta).
    for (var su = 0; su < 4; su++) {
      final m = <int, KCard>{};
      for (final c in nat) {
        if (suitOf(c) == su) m.putIfAbsent(rankOf(c), () => c);
      }
      KCard? at(int r) => m[r == 14 ? 1 : r];
      for (var a = 1; a <= 12; a++) {
        if (at(a) == null) continue;
        for (var b = a + 1; b <= 14; b++) {
          if (at(b) == null) break;
          if (b - a >= 2) out.add([for (var r = a; r <= b; r++) at(r)!]);
        }
      }
      if (js.isEmpty) continue;
      // Joker: iki gerçek kart arasında tek boşluk ya da iki ardışığın ucu.
      for (var a = 1; a <= 13; a++) {
        final ca = at(a);
        if (ca == null) continue;
        final c1 = at(a + 1), c2 = a + 2 <= 14 ? at(a + 2) : null;
        if (c1 != null) out.add([ca, c1, js.first]);
        if (c1 == null && c2 != null) out.add([ca, js.first, c2]);
      }
    }
    return [for (final x in out) if (isMeld(x)) x];
  }

  /// Birbirine değmeyen perlerin en değerli seçimi.
  (List<List<KCard>>, int) bestMelds(List<KCard> hand, {KCard? mustUse}) {
    final ms = melds(hand);
    final vals = [for (final m in ms) meldValue(m)];
    var best = <List<KCard>>[];
    var bestV = 0;
    final cur = <List<KCard>>[];
    final used = <KCard>{};
    var steps = 0;
    void go(int i, int v) {
      if (++steps > 20000) return;
      final ok = mustUse == null || used.contains(mustUse);
      if (ok && v > bestV) {
        bestV = v;
        best = List.of(cur);
      }
      for (var k = i; k < ms.length; k++) {
        final m = ms[k];
        if (m.any(used.contains)) continue;
        used.addAll(m);
        cur.add(m);
        go(k + 1, v + vals[k]);
        cur.removeLast();
        used.removeAll(m);
      }
    }

    go(0, 0);
    return (best, bestV);
  }


  /// Masadaki (sıralı) perde [ji]. kart joker ise, yerine [c] konabilir mi.
  /// Kütte eksik renklerden biri; seride jokerin durduğu yerdeki değer ve
  /// serinin rengi (As başta 1, sonda 14 sayılır).
  static bool fitsJoker(List<KCard> meld, int ji, KCard c) {
    if (ji < 0 || ji >= meld.length || !isJokerCard(meld[ji]) || isJokerCard(c)) return false;
    final m2 = List.of(meld)..[ji] = c;
    if (!isMeld(m2)) return false;
    final nat = [for (var i = 0; i < meld.length; i++) if (!isJokerCard(meld[i])) i];
    final r0 = rankOf(meld[nat.first]);
    if (nat.every((i) => rankOf(meld[i]) == r0)) return rankOf(c) == r0;
    if (suitOf(c) != suitOf(meld[nat.first])) return false;
    for (final aceHigh in const [false, true]) {
      int rk(KCard x) => rankOf(x) == 1 && aceHigh ? 14 : rankOf(x);
      final base = rk(meld[nat.first]) - nat.first;
      if (!nat.every((i) => rk(meld[i]) - i == base)) continue;
      final want = base + ji;
      if (want < 1 || want > 14) return false;
      return rankOf(c) == (want == 14 ? 1 : want);
    }
    return false;
  }

  /// Joker değişimleri: (eldeki kart, masadaki per sırası). Yalnız açmış
  /// oyuncu, atıktan alınmış kart beklemiyorken ve alınan joker aynı turda
  /// kullanılabilecekse.
  List<TAction> swapActions(TableState s) {
    final p = s.turn;
    if (!jokerSwap || !opened(s, p) || s.vars[0] != 1 || s.vars[3] != 0) return const [];
    final h = s.hands[p];
    final ms = tableMelds(s);
    final out = <TAction>[];
    final seen = <String>{};
    for (var i = 0; i < ms.length; i++) {
      for (var ji = 0; ji < ms[i].length; ji++) {
        if (!isJokerCard(ms[i][ji])) continue;
        for (final c in h) {
          if (!fitsJoker(ms[i], ji, c) || !seen.add('$i/${c % 52}')) continue;
          if (_jokerUsable(s, i, ji, c)) out.add(TAction(6, [c], i));
        }
      }
    }
    return out;
  }

  bool _jokerUsable(TableState s, int mi, int ji, KCard c) {
    final j = tableMelds(s)[mi][ji];
    final h = [...s.hands[s.turn].where((x) => x != c), j];
    if (melds(h).any((m) => m.contains(j))) return true;
    final ms = tableMelds(s);
    for (var i = 0; i < ms.length; i++) {
      final m = i == mi ? (List.of(ms[i])..[ji] = c) : ms[i];
      if (isMeld([...m, j])) return true;
    }
    return false;
  }

  // ---------------------------------------------------------------- durum

  bool opened(TableState s, int p) => (s.vars[1] >> p) & 1 == 1;
  List<List<KCard>> tableMelds(TableState s) => s.piles.length > 3 ? s.piles.sublist(3) : const [];
  KCard? takenDiscard(TableState s) => s.vars[3] > 0 ? s.vars[3] - 1 : null;

  void _sort(List<KCard> h) => h.sort((a, b) {
        int k(KCard c) => isJokerCard(c) ? 1000 + c : suitOf(c) * 20 + rankOf(c);
        return k(a).compareTo(k(b));
      });

  @override
  TableState deal(List<KCard> shuffled, int dealer) {
    final deck = List.of(shuffled);
    final hands = [for (var p = 0; p < seats; p++) <KCard>[]];
    for (var r = 0; r < handSize; r++) {
      for (var p = 0; p < seats; p++) {
        hands[(dealer + 1 + p) % seats].add(deck.removeLast());
      }
    }
    for (final h in hands) {
      _sort(h);
    }
    return TableState(seats: seats, hands: hands, piles: [deck, [deck.removeLast()], []], turn: (dealer + 1) % seats);
  }

  /// Açılış hamlesi (açmamış oyuncu): en değerli per seçimi barajı geçerse.
  List<KCard>? openingCards(TableState s, int p) {
    final (ms, v) = bestMelds(s.hands[p], mustUse: takenDiscard(s));
    if (ms.isEmpty || v < openMin) return null;
    return [for (final m in ms) ...m];
  }

  bool canTakeDiscard(TableState s) {
    if (s.piles[1].isEmpty) return false;
    final p = s.turn;
    final top = s.piles[1].last;
    final h = [...s.hands[p], top];
    if (!opened(s, p)) {
      final (ms, v) = bestMelds(h, mustUse: top);
      return ms.isNotEmpty && v >= openMin;
    }
    if (melds(h).any((m) => m.contains(top))) return true;
    return tableMelds(s).any((m) => isMeld([...m, top]));
  }

  @override
  List<TAction> legalActions(TableState s) {
    final p = s.turn;
    final h = s.hands[p];
    if (s.vars[0] == 0) {
      return [const TAction(1, [], 0), if (canTakeDiscard(s)) const TAction(1, [], 1)];
    }
    final out = <TAction>[];
    if (!opened(s, p)) {
      final o = openingCards(s, p);
      if (o != null) out.add(TAction(5, o));
    } else {
      for (final m in melds(h)) {
        out.add(TAction(2, m));
      }
      final ms = tableMelds(s);
      for (final c in {...h}) {
        for (var i = 0; i < ms.length; i++) {
          if (isMeld([...ms[i], c])) out.add(TAction(3, [c], i));
        }
      }
      out.addAll(swapActions(s));
    }
    final taken = takenDiscard(s);
    if (taken != null && h.contains(taken)) {
      final use = out.where((a) => a.cards.contains(taken)).toList();
      if (use.isNotEmpty) return use;
    }
    for (final c in h) {
      if (c != taken) out.add(TAction(0, [c]));
    }
    if (out.isEmpty) {
      for (final c in h) {
        out.add(TAction(0, [c]));
      }
    }
    return out;
  }

  /// Açılış kartlarını perlere ayır (sıra korunur).
  List<List<KCard>> _split(List<KCard> cards) {
    final out = <List<KCard>>[];
    var rest = List.of(cards);
    while (rest.isNotEmpty) {
      var found = false;
      for (var n = rest.length; n >= 3 && !found; n--) {
        final m = rest.sublist(0, n);
        if (isMeld(m)) {
          out.add(m);
          rest = rest.sublist(n);
          found = true;
        }
      }
      if (!found) {
        out.add(rest);
        break;
      }
    }
    return out;
  }

  void _lay(TableState s, List<KCard> m) {
    s.piles.add(_ordered(m));
    _refresh(s);
  }

  /// Masada perin kartları sıralı görünsün (joker yerinde).
  List<KCard> _ordered(List<KCard> m) {
    final nat = m.where((c) => !isJokerCard(c)).toList();
    final js = m.where(isJokerCard).toList();
    if (nat.length >= 2 && nat.every((c) => rankOf(c) == rankOf(nat.first))) return [...nat, ...js];
    for (final aceHigh in const [false, true]) {
      int r(KCard c) => rankOf(c) == 1 && aceHigh ? 14 : rankOf(c);
      final ns = List.of(nat)..sort((a, b) => r(a).compareTo(r(b)));
      final jl = List.of(js);
      final out = <KCard>[ns.first];
      var ok = true;
      for (var i = 1; i < ns.length && ok; i++) {
        for (var g = r(ns[i - 1]) + 1; g < r(ns[i]); g++) {
          if (jl.isEmpty) {
            ok = false;
            break;
          }
          out.add(jl.removeLast());
        }
        out.add(ns[i]);
      }
      if (!ok) continue;
      var top = r(ns.last), bottom = r(ns.first);
      while (jl.isNotEmpty && top < (aceHigh ? 14 : 13)) {
        out.add(jl.removeLast());
        top++;
      }
      while (jl.isNotEmpty && bottom > (aceHigh ? 2 : 1)) {
        out.insert(0, jl.removeLast());
        bottom--;
      }
      if (jl.isEmpty) return out;
    }
    return m;
  }

  void _refresh(TableState s) {
    s.piles[2]
      ..clear()
      ..addAll([for (final m in tableMelds(s)) ...m]);
  }

  @override
  void apply(TableState s, TAction a) {
    final p = s.turn;
    final h = s.hands[p];
    s.lastSeat = p;
    s.last = a;
    switch (a.kind) {
      case 1:
        s.vars[4] = opened(s, p) ? 1 : 0;
        if (a.target == 1 && s.piles[1].isNotEmpty) {
          final c = s.piles[1].removeLast();
          h.add(c);
          s.vars[3] = c + 1;
        } else {
          if (s.piles[0].isEmpty) _reshuffle(s);
          if (s.over) return;
          h.add(s.piles[0].removeLast());
        }
        _sort(h);
        s.vars[0] = 1;
        return;
      case 5:
        for (final c in a.cards) {
          h.remove(c);
        }
        for (final m in _split(a.cards)) {
          _lay(s, m);
        }
        s.vars[1] |= 1 << p;
      case 2:
        for (final c in a.cards) {
          h.remove(c);
        }
        _lay(s, a.cards);
      case 6:
        // Joker değişimi: gerçek kart jokerin yerine, joker ele; aynı turda
        // kullanılmalı (atıktan alınan kart gibi işaretlenir).
        final c = a.cards.first;
        final i = 3 + a.target;
        final ji = [for (var k = 0; k < s.piles[i].length; k++) k].firstWhere((k) => fitsJoker(s.piles[i], k, c), orElse: () => -1);
        if (ji < 0) return;
        final j = s.piles[i][ji];
        h.remove(c);
        s.piles[i][ji] = c;
        s.piles[i] = _ordered(s.piles[i]);
        h.add(j);
        _sort(h);
        s.vars[3] = j + 1;
        _refresh(s);
        return;
      case 3:
        h.remove(a.cards.first);
        final i = 3 + a.target;
        s.piles[i] = _ordered([...s.piles[i], a.cards.first]);
        _refresh(s);
      case 0:
        h.remove(a.cards.first);
        s.piles[1].add(a.cards.first);
        s.vars[0] = 0;
        s.vars[3] = 0;
        if (h.isNotEmpty) s.turn = (p + 1) % seats;
    }
    if (a.cards.contains(takenDiscard(s))) s.vars[3] = 0;
    if (h.isEmpty && !s.over) _finish(s, p);
  }

  void _reshuffle(TableState s) {
    if (s.vars[2] >= 2 || s.piles[1].length < 2) {
      _finish(s, -1);
      return;
    }
    s.vars[2]++;
    final top = s.piles[1].removeLast();
    s.piles[0].addAll(s.piles[1].reversed);
    s.piles[1]
      ..clear()
      ..add(top);
  }

  /// Elde kalan kartların cezası (konken yapıldıysa iki katı).
  int handPenalty(TableState s, int p) {
    final v = s.hands[p].fold<int>(0, (a, c) => a + penalty(c));
    return konkenDouble && s.vars[5] == 1 ? 2 * v : v;
  }

  void _finish(TableState s, int winner) {
    s.over = true;
    // Konken: bu turun başında açmamışken bütün elini bitirdi.
    s.vars[5] = winner >= 0 && s.vars[4] == 0 ? 1 : 0;
    final left = [for (var p = 0; p < seats; p++) handPenalty(s, p)];
    for (var p = 0; p < seats; p++) {
      s.scores[p] = p == winner ? left.fold<int>(0, (a, b) => a + b) : -left[p];
    }
  }

  @override
  String? moveBanner(TableState before, TableState after, int seat, String lang) {
    if (after.over && after.vars[5] == 1 && before.vars[5] == 0) {
      return Strings.tx(lang, 'Konken! Cezalar ×2', 'Konken! Penalties ×2');
    }
    return null;
  }

  String _name(KCard c, String lang) => isJokerCard(c) ? '★' : rankName(rankOf(c), lang);

  @override
  String actionLabel(TAction a, String lang) => switch (a.kind) {
        1 => a.target == 0 ? kt(lang, 'drawStock') : Strings.tx(lang, 'Atıktan al', 'Take discard'),
        5 => '${kt(lang, 'meld')} ✓',
        2 => a.cards.map((c) => _name(c, lang)).join(' '),
        3 => '${_name(a.cards.first, lang)} → ${a.target + 1}',
        6 => '${_name(a.cards.first, lang)} ⇄ ★ ${a.target + 1}',
        _ => '${Strings.tx(lang, 'Atık', 'Discard')}: ${_name(a.cards.first, lang)}',
      };

  @override
  bool isCardPlay(TAction a) => a.kind == 0;

  @override
  TAction quick(TableState s, SeededRandom r) {
    final p = s.turn;
    final h = s.hands[p];
    final l = legalActions(s);
    if (s.vars[0] == 0) {
      return l.contains(const TAction(1, [], 1)) ? const TAction(1, [], 1) : const TAction(1, [], 0);
    }
    if (l.every((a) => a.kind != 0)) {
      l.sort((a, b) => b.cards.length.compareTo(a.cards.length));
      return l.first;
    }
    final open = l.where((a) => a.kind == 5).toList();
    if (open.isNotEmpty) return open.first;
    // Masadaki jokeri al: aynı turda kullanılacağı kesin (yoksa önerilmez).
    final swap = l.where((a) => a.kind == 6).toList();
    if (swap.isNotEmpty) return swap.first;
    final meld = l.where((a) => a.kind == 2).toList()..sort((a, b) => b.cards.length.compareTo(a.cards.length));
    if (meld.isNotEmpty) return meld.first;
    final lay = l.where((a) => a.kind == 3 && !isJokerCard(a.cards.first)).toList();
    if (lay.isNotEmpty) return lay[r.nextInt(lay.length)];
    if (h.length == 1) {
      final any = l.where((a) => a.kind == 3).toList();
      if (any.isNotEmpty) return any.first;
    }
    // At: hiçbir perde olmayan, komşusu az, cezası yüksek kart; joker tutulur.
    final inMeld = {for (final m in melds(h)) ...m};
    TAction? best;
    var bv = -1 << 20;
    for (final a in l) {
      if (a.kind != 0) continue;
      final c = a.cards.first;
      var v = penalty(c) * 2 + r.nextInt(3);
      if (isJokerCard(c)) v -= 1000;
      if (inMeld.contains(c)) v -= 60;
      if (!isJokerCard(c)) {
        v -= h.where((x) => !isJokerCard(x) && x != c && rankOf(x) == rankOf(c)).length * 9;
        v -= h.where((x) => !isJokerCard(x) && suitOf(x) == suitOf(c) && (rankOf(x) - rankOf(c)).abs() <= 2 && x != c).length * 6;
      }
      if (v > bv) {
        bv = v;
        best = a;
      }
    }
    return best ?? l.first;
  }

  @override
  String status(TableState s, String lang) {
    if (opened(s, 0)) return '';
    return '${kt(lang, 'need')}: $openMin+';
  }
}
