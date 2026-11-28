import 'dart:math' as math;

import 'package:studio_core/core/rng.dart';

import 'cards.dart';
import 'kart_texts.dart';
import 'mahjong_ai.dart';
import 'table_engine.dart';
import 'tile_painter.dart';

/// Mahjong türleri: 0..8 daire, 9..17 bambu, 18..26 karakter, 27..30 rüzgâr
/// (doğu, güney, batı, kuzey), 31..33 ejder; 34..41 çiçek/mevsim.
bool mjSuited(int k) => k < 27;
bool mjHonor(int k) => k >= 27 && k < 34;
bool mjTerminalOrHonor(int k) => mjHonor(k) || (mjSuited(k) && (k % 9 == 0 || k % 9 == 8));

enum MahjongStyle { classic, riichi, hongKong, sanma }

/// Elin 4 grup + 1 çift (ya da yedi çift) olup olmadığı. [counts] 34 türlük
/// sayılar, [sets] gereken grup sayısı.
bool mjComplete(List<int> counts, int sets) {
  for (var k = 0; k < 34; k++) {
    if (counts[k] < 2) continue;
    counts[k] -= 2;
    final ok = _sets(counts, sets, chows: true);
    counts[k] += 2;
    if (ok) return true;
  }
  return false;
}

/// Yalnızca üçlülerle (chow olmadan) çözülebiliyor mu?
bool mjCompleteNoChow(List<int> counts, int sets) {
  for (var k = 0; k < 34; k++) {
    if (counts[k] < 2) continue;
    counts[k] -= 2;
    final ok = _sets(counts, sets, chows: false);
    counts[k] += 2;
    if (ok) return true;
  }
  return false;
}

bool _sets(List<int> c, int need, {required bool chows}) {
  var f = -1;
  for (var k = 0; k < 34; k++) {
    if (c[k] > 0) {
      f = k;
      break;
    }
  }
  if (f < 0) return need == 0;
  if (need == 0) return false;
  if (c[f] >= 3) {
    c[f] -= 3;
    final ok = _sets(c, need - 1, chows: chows);
    c[f] += 3;
    if (ok) return true;
  }
  if (chows && mjSuited(f) && f % 9 <= 6 && c[f + 1] > 0 && c[f + 2] > 0) {
    c[f]--;
    c[f + 1]--;
    c[f + 2]--;
    final ok = _sets(c, need - 1, chows: chows);
    c[f]++;
    c[f + 1]++;
    c[f + 2]++;
    if (ok) return true;
  }
  return false;
}

/// Hazıra uzaklık (shanten): -1 tamam, 0 bir taş eksik (tenpai). [needSets]
/// kapalı elde gereken grup sayısı; [sevenPairs] yedi çifti de hesaba katar.
int mjShanten(List<int> c, int needSets, {bool sevenPairs = false}) {
  var best = 2 * needSets;
  var sets = 0, part = 0, pair = 0;
  void scan(int k) {
    while (k < 34 && c[k] == 0) {
      k++;
    }
    if (k >= 34) {
      final p = part < needSets - sets ? part : needSets - sets;
      final v = 2 * needSets - 2 * sets - p - pair;
      if (v < best) best = v;
      return;
    }
    if (c[k] >= 3) {
      c[k] -= 3;
      sets++;
      scan(k);
      sets--;
      c[k] += 3;
    }
    final suited = k < 27;
    if (suited && k % 9 <= 6 && c[k + 1] > 0 && c[k + 2] > 0) {
      c[k]--;
      c[k + 1]--;
      c[k + 2]--;
      sets++;
      scan(k);
      sets--;
      c[k]++;
      c[k + 1]++;
      c[k + 2]++;
    }
    if (pair == 0 && c[k] >= 2) {
      c[k] -= 2;
      pair = 1;
      scan(k);
      pair = 0;
      c[k] += 2;
    }
    if (sets + part < needSets) {
      if (c[k] >= 2) {
        c[k] -= 2;
        part++;
        scan(k);
        part--;
        c[k] += 2;
      }
      if (suited && k % 9 <= 7 && c[k + 1] > 0) {
        c[k]--;
        c[k + 1]--;
        part++;
        scan(k);
        part--;
        c[k]++;
        c[k + 1]++;
      }
      if (suited && k % 9 <= 6 && c[k + 2] > 0) {
        c[k]--;
        c[k + 2]--;
        part++;
        scan(k);
        part--;
        c[k]++;
        c[k + 2]++;
      }
    }
    c[k]--;
    scan(k);
    c[k]++;
  }

  scan(0);
  var v = best;
  if (sevenPairs) {
    var pairs = 0, kinds = 0;
    for (final x in c) {
      if (x >= 2) pairs++;
      if (x >= 1) kinds++;
    }
    final sp = 6 - pairs + (kinds < 7 ? 7 - kinds : 0);
    if (sp < v) v = sp;
  }
  return v;
}

const _orphans = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33];

/// Kokushi musou (on üç yetim): her uç ve onur taşından biri + bir çift.
bool mjKokushi(List<int> c) {
  var pair = false;
  for (var k = 0; k < 34; k++) {
    if (_orphans.contains(k)) {
      if (c[k] == 0 || c[k] > 2) return false;
      if (c[k] == 2) {
        if (pair) return false;
        pair = true;
      }
    } else if (c[k] > 0) {
      return false;
    }
  }
  return pair;
}

bool mjSevenPairs(List<int> counts) {
  var pairs = 0;
  for (final v in counts) {
    if (v == 2) {
      pairs++;
    } else if (v != 0) {
      return false;
    }
  }
  return pairs == 7;
}

/// Mahjong: dört (sanma'da üç) oyuncu, 13 taş. Sırası gelen duvardan çeker ve
/// bir taş atar. Atılan taşı başka oyuncular alabilir: kazanmak için
/// (öncelikli), üçlü/dörtlü tamamlamak için ya da yalnızca sıradaki oyuncu
/// sıralı üçlü için. Dört grup ve bir çift (ya da yedi çift) toplayan kazanır.
///
/// piles: 0 duvar (kapalı), 1 atıklar, 2..2+n açık grupları, 2+n..2+2n grup
/// kodları (gösterilmez: tür*100 + çeşit; 1 sıralı, 2 üçlü, 3 açık dörtlü,
/// 4 kapalı dörtlü), 2+2n..2+3n oyuncuların attığı taşlar (alınanlar dahil;
/// furiten ve savunma için).
/// vars: 0 aşama (0 çek, 1 at, 2 kazanma sorusu, 3 üçlü/dörtlü sorusu,
/// 4 sıralı sorusu), 1 atan, 2 sorulan sıra (atandan uzaklık), 3 dora türü,
/// 4 riichi bitleri, 5 kazanan + 1, 6 son çekilen taş + 1, 7 dağıtan,
/// 8 kendi çekişiyle mi kazandı, 9 geçici furiten bitleri (ron fırsatını
/// geçen; kendi atışına kadar), 10 riichi furiteni bitleri (el sonuna kadar),
/// 11 atık taşı alıp (pung/chow) henüz atmamış: kazanamaz, kong açamaz,
/// 12 kazanan elin fu'su (Riichi), 13 ippatsu bitleri (riichi'den sonra
/// kendi ikinci atışına ve araya alım girmeden), 14 kong sonrası çekiş
/// (rinshan).
class MahjongRules extends TableRules {
  final MahjongStyle style;

  /// Tur rüzgârı (0 doğu, 1 güney, 2 batı, 3 kuzey): o rüzgârın üçlüsü bir
  /// puan daha getirir. Maçta turlarla ilerler.
  final int roundWind;

  /// Rakip yapay zekâsının ustalığı: 0 kolay, 1 orta, 2 zor (zorluk
  /// düzeyinden; bkz. [skillFor]). Oyuncunun koltuğu (0) için ipucu ve
  /// doğrulamada her zaman en güçlüsü kullanılır.
  final int skill;
  const MahjongRules([this.style = MahjongStyle.classic, this.roundWind = 0, this.skill = 2]);

  /// Zorluk (1..10) → yapay zekâ ustalığı.
  static int skillFor(int difficulty) => difficulty <= 3 ? 0 : (difficulty <= 6 ? 1 : 2);

  @override
  TableRules forDifficulty(int difficulty) => MahjongRules(style, roundWind, skillFor(difficulty));

  /// Monte Carlo benzetimi yerine doğrudan sezgisel karar (çok uzun eller).
  @override
  bool get heuristicAI => true;

  /// Maç: Riichi/Sanma Doğu + Güney turu (25.000 puanla başlanır); klasik ve
  /// Hong Kong dört rüzgâr turu. Sonuç [MahjongMatchPlan]'da hesaplanır.
  @override
  MatchFormat get matchFormat => riichiLike ? MatchFormat(start: 25000, deals: seats * 2) : MatchFormat(deals: seats * 4);

  /// Hong Kong "yarı acı" ödeme çizelgesi (fan başına, ödeyen başına).
  static const hkPay = [1, 2, 4, 8, 16, 24, 32, 48, 64, 96, 128];

  /// Riichi: han → ron değeri (çocuk / doğu).
  /// Riichi temel puanı: fu × 2^(han+2) (en çok 2000 = mangan); 5 han
  /// mangan, 6-7 haneman, 8-10 baiman, 11-12 sanbaiman, 13+ yakuman.
  static int riichiBasic(int han, int fu) {
    if (han >= 13) return 8000;
    if (han >= 11) return 6000;
    if (han >= 8) return 4000;
    if (han >= 6) return 3000;
    if (han >= 5) return 2000;
    final b = fu * (1 << (han.clamp(1, 4) + 2));
    return b > 2000 ? 2000 : b;
  }

  static int _up100(num v) => (v / 100).ceil() * 100;

  /// Ron değeri (çocuk 4×, doğu 6× temel puan, 100'e yukarı).
  static int riichiPay(int han, {required bool dealer, int fu = 30}) => _up100(riichiBasic(han, fu) * (dealer ? 6 : 4));

  /// Elin maç puanları: Riichi'de gerçek puan değerleri, Hong Kong'da fan
  /// çizelgesi; atan (ron) bütün değeri öder, kendi çekişte herkes payını öder.
  @override
  List<int> matchPoints(TableState s) {
    final w = s.vars[5] - 1;
    if (w < 0 || style == MahjongStyle.classic) return List.of(s.scores);
    final han = s.scores[w] ~/ (seats - 1);
    final tsumo = s.vars[8] == 1;
    final int total;
    if (style == MahjongStyle.hongKong) {
      total = hkPay[han.clamp(0, 10)] * (seats - 1);
    } else {
      total = riichiPay(han, dealer: seatWind(s, w) == 0, fu: fuOf(s));
    }
    final out = List<int>.filled(seats, 0);
    if (tsumo) {
      if (style == MahjongStyle.hongKong) {
        final per = total ~/ (seats - 1);
        for (var p = 0; p < seats; p++) {
          if (p != w) out[p] = -per;
        }
        out[w] = per * (seats - 1);
      } else {
        // Riichi kendi çekiş: doğu kazanırsa herkes üçte bir; çocuk kazanırsa
        // doğu yarısını, diğerleri dörtte birini öder (100'e yukarı yuvarlanır).
        final basic = riichiBasic(han, fuOf(s));
        final dealerWin = seatWind(s, w) == 0;
        var sum = 0;
        for (var p = 0; p < seats; p++) {
          if (p == w) continue;
          final pay = dealerWin ? _up100(basic * 2) : (seatWind(s, p) == 0 ? _up100(basic * 2) : _up100(basic));
          out[p] = -pay;
          sum += pay;
        }
        out[w] = sum;
      }
    } else {
      var from = -1;
      for (var p = 0; p < seats; p++) {
        if (p != w && s.scores[p] < 0) from = p;
      }
      if (from < 0) return List.of(s.scores);
      out[from] = -total;
      out[w] = total;
    }
    return out;
  }

  bool get riichiLike => style == MahjongStyle.riichi || style == MahjongStyle.sanma;

  /// Kazanan elin fu'su (kayıtlı değilse 30).
  int fuOf(TableState s) => s.vars.length > 12 && s.vars[12] > 0 ? s.vars[12] : 30;

  /// Riichi fu hesabı (EMA): 20 taban; kapalı ron +10; kendi çekiş +2 (pinfu
  /// hariç); üçlüler (açık/kapalı, basit/uç-onur 2/4/4/8, dörtlüler 4 katı);
  /// yakuhai çift +2 (rüzgâr ikiliyse +4); kanchan/penchan/tanki bekleyişi +2;
  /// 10'a yukarı. Yedi çift 25; pinfu kendi çekiş 20, ron 30; açık 20 → 30.
  /// [win] kazandıran taş; el kazanan taşı içerir.
  int riichiFu(TableState s, int p, KCard win, {required bool selfDraw}) {
    final c = counts(s.hands[p]);
    if (openSets(s, p) == 0 && mjSevenPairs(c)) return 25;
    final closed = concealed(s, p);
    final wk = mjKind(win);
    bool th(int k) => mjTerminalOrHonor(k);
    var meldFu = 0;
    for (final code in codes(s, p)) {
      final k = code ~/ 100, kind = code % 100;
      if (kind == 2) meldFu += th(k) ? 4 : 2;
      if (kind == 3) meldFu += th(k) ? 16 : 8;
      if (kind == 4) meldFu += th(k) ? 32 : 16;
    }
    var best = 0;
    for (final (pair, sets) in riichiDecompositions(List.of(c), 4 - openSets(s, p))) {
      var pairFu = 0;
      if (pair >= 31) pairFu += 2;
      if (pair == 27 + seatWind(s, p)) pairFu += 2;
      if (pair == 27 + roundWind.clamp(0, 3)) pairFu += 2;
      // Kazanan taşın her olası yeri (en yüksek fu seçilir).
      final places = <(int, int)>[]; // (bekleyiş fu, atıkla tamamlanan üçlünün sırası; -1 yok)
      if (pair == wk) places.add((2, -1));
      for (var i = 0; i < sets.length; i++) {
        final (t, k) = sets[i];
        if (t == 1 && wk >= k && wk <= k + 2) {
          final kanchan = wk == k + 1;
          final penchan = (k % 9 == 0 && wk == k + 2) || (k % 9 == 6 && wk == k);
          places.add((kanchan || penchan ? 2 : 0, -1));
        }
        if (t == 2 && k == wk) places.add((0, i));
      }
      if (places.isEmpty) places.add((0, -1));
      for (final (waitFu, ronPung) in places) {
        var pungFu = 0;
        for (var i = 0; i < sets.length; i++) {
          final (t, k) = sets[i];
          if (t != 2) continue;
          final open = !selfDraw && i == ronPung;
          pungFu += (th(k) ? 4 : 2) * (open ? 1 : 2);
        }
        final allChows = sets.every((x) => x.$1 == 1) && codes(s, p).isEmpty;
        int fu;
        if (closed && allChows && pairFu == 0 && waitFu == 0) {
          fu = selfDraw ? 20 : 30; // pinfu
        } else {
          fu = 20 + meldFu + pungFu + pairFu + waitFu + (closed && !selfDraw ? 10 : 0) + (selfDraw ? 2 : 0);
          if (!closed && fu == 20) fu = 30;
          fu = (fu / 10).ceil() * 10;
        }
        if (fu > best) best = fu;
      }
    }
    return best == 0 ? 30 : best;
  }
  bool get flowers => style == MahjongStyle.hongKong;

  @override
  int get seats => style == MahjongStyle.sanma ? 3 : 4;
  @override
  int get tileStyle => kTileMahjong;
  @override
  double get tileAspect => 1.36;

  @override
  List<KCard> deck() => [
        for (var k = 0; k < 34; k++)
          if (!(style == MahjongStyle.sanma && k >= 19 && k <= 25))
            for (var c = 0; c < 4; c++) 2000 + k * 4 + c,
        if (flowers)
          for (var i = 0; i < 8; i++) 2200 + i,
      ];

  static const _you = [
    'Sen', 'You', 'Du', 'Tú', 'Vous', 'أنت', 'تو', 'את/ה', 'آپ', 'Вы', 'Ви', 'Ty', 'Ty', 'Tu', 'Te', 'Εσύ', 'Tu', 'Você', 'Jij', 'Du', 'Dig', 'Deg', 'Sinä', 'あなた', '나', '你', 'आप', 'আপনি', 'Kamu', 'Anda', 'คุณ', 'Bạn', 'Ikaw',
  ];
  static const _wall = [
    'Duvar', 'Wall', 'Mauer', 'Muro', 'Mur', 'الجدار', 'دیوار', 'חומה', 'دیوار', 'Стена', 'Стіна', 'Mur', 'Zeď', 'Zid', 'Fal', 'Τείχος', 'Muro', 'Muralha', 'Muur', 'Mur', 'Mur', 'Mur', 'Muuri', '山', '패산', '牌墙', 'दीवार', 'দেয়াল', 'Tembok', 'Tembok', 'กำแพง', 'Tường', 'Pader',
  ];
  static const _discards = [
    'Atılanlar', 'Discards', 'Abwürfe', 'Descartes', 'Défausses', 'المرميات', 'دورریخته‌ها', 'זרוקים', 'پھینکے گئے', 'Сброс', 'Скид', 'Odrzucone', 'Odhozené', 'Aruncate', 'Dobottak', 'Πεταμένα', 'Scarti', 'Descartes', 'Afgelegd', 'Slängda', 'Kasserede', 'Kastede', 'Hylätyt', '捨て牌', '버림패', '弃牌', 'फेंके गए', 'ফেলা টুকরো', 'Buangan', 'Buangan', 'ที่ทิ้ง', 'Quân bỏ', 'Itinapon',
  ];

  @override
  List<PileView> get pileViews => [
        const PileView('Duvar', 'Wall', faceUp: false, labels: _wall),
        const PileView('Atılanlar', 'Discards', spread: true, maxShown: 48, labels: _discards),
        const PileView('Sen', 'You', spread: true, maxShown: 20, labels: _you),
        for (var p = 1; p < seats; p++) PileView('Rakip $p', 'Rival $p', spread: true, maxShown: 20, labels: [for (final r in kKartTexts['rival']!) '$r $p']),
      ];

  int get exposedBase => 2;
  int get codeBase => 2 + seats;
  int get riverBase => 2 + 2 * seats;

  @override
  TableState deal(List<KCard> shuffled, int dealer) {
    final wall = List.of(shuffled);
    final hands = [for (var p = 0; p < seats; p++) <KCard>[]];
    final piles = <List<KCard>>[wall, [], for (var p = 0; p < seats * 3; p++) <KCard>[]];
    final s = TableState(seats: seats, hands: hands, piles: piles, vars: List.filled(15, 0), turn: dealer);
    for (var k = 0; k < 13; k++) {
      for (var p = 0; p < seats; p++) {
        _draw(s, p);
      }
    }
    for (final h in hands) {
      h.sort();
    }
    if (riichiLike) {
      // Dora göstergesi: duvarın başındaki taş; dora bir sonraki tür.
      final ind = mjKind(wall.first);
      s.vars[3] = ind < 27 ? (ind ~/ 9) * 9 + (ind % 9 + 1) % 9 : (ind < 31 ? 27 + (ind - 27 + 1) % 4 : 31 + (ind - 31 + 1) % 3);
      // Sanma'da karakter 2-8 yok: 1 karakter göstergesinin dorası 9 karakter.
      if (style == MahjongStyle.sanma && ind == 18) s.vars[3] = 26;
    }
    s.vars[7] = dealer;
    s.vars[0] = 0;
    return s;
  }

  /// Duvardan bir taş çek; çiçekse açığa koy ve yenisini çek.
  bool _draw(TableState s, int p) {
    while (true) {
      if (s.piles[0].length <= (riichiLike ? 14 : 0)) return false;
      final t = s.piles[0].removeLast();
      if (mjKind(t) >= 34) {
        s.piles[exposedBase + p].add(t);
        continue;
      }
      s.hands[p].add(t);
      s.vars[6] = t + 1;
      if (s.vars.length > 11) s.vars[11] = 0;
      if (s.vars.length > 14) s.vars[14] = 0;
      return true;
    }
  }

  List<int> counts(List<KCard> tiles) {
    final c = List.filled(34, 0);
    for (final t in tiles) {
      final k = mjKind(t);
      if (k < 34) c[k]++;
    }
    return c;
  }

  List<int> codes(TableState s, int p) => s.piles[codeBase + p];
  int openSets(TableState s, int p) => codes(s, p).length;
  bool concealed(TableState s, int p) => codes(s, p).every((c) => c % 100 == 4);
  bool inRiichi(TableState s, int p) => (s.vars[4] >> p) & 1 == 1;
  int seatWind(TableState s, int p) => (p - s.vars[7] + seats) % seats;

  /// [extra] taşıyla birlikte elin tamam olup olmadığı ve puanı (yoksa -1).
  int winValue(TableState s, int p, KCard? extra, {required bool selfDraw}) {
    final tiles = [...s.hands[p], if (extra != null) extra];
    final c = counts(tiles);
    final need = 4 - openSets(s, p);
    if (riichiLike && openSets(s, p) == 0 && mjKokushi(c)) return 13; // kokushi musou (yakuman)
    final seven = openSets(s, p) == 0 && mjSevenPairs(c);
    if (!seven && !mjComplete(List.of(c), need)) return -1;
    // Bütün taşlar (açık gruplar dahil, çiçek hariç).
    final all = List.of(c);
    for (final code in codes(s, p)) {
      final k = code ~/ 100, kind = code % 100;
      if (kind == 1) {
        all[k]++;
        all[k + 1]++;
        all[k + 2]++;
      } else {
        all[k] += kind >= 3 ? 4 : 3;
      }
    }
    final suits = <int>{for (var k = 0; k < 27; k++) if (all[k] > 0) k ~/ 9};
    final honors = [for (var k = 27; k < 34; k++) all[k]].any((v) => v > 0);
    final full = suits.length == 1 && !honors;
    final half = suits.length == 1 && honors;
    final allPungs = !seven && codes(s, p).every((x) => x % 100 != 1) && mjCompleteNoChow(List.of(c), need);
    var dragons = 0;
    for (var k = 31; k < 34; k++) {
      if (all[k] >= 3) dragons++;
    }
    final sw = all[27 + seatWind(s, p)] >= 3 ? 1 : 0;
    final pw = all[27 + roundWind.clamp(0, 3)] >= 3 ? 1 : 0;
    final closed = concealed(s, p);
    final simples = [for (var k = 0; k < 34; k++) if (all[k] > 0) k].every((k) => !mjTerminalOrHonor(k));
    switch (style) {
      case MahjongStyle.classic:
        return 1 + (selfDraw ? 1 : 0) + (closed ? 1 : 0) + (full ? 4 : (half ? 2 : 0)) + (allPungs ? 2 : 0) + dragons + sw + pw + (seven ? 2 : 0);
      case MahjongStyle.hongKong:
        final fl = s.piles[exposedBase + p].where((t) => mjKind(t) >= 34).toList();
        final own = fl.where((t) => (mjKind(t) - 34) % 4 == seatWind(s, p)).length;
        final allChows = !seven && codes(s, p).every((x) => x % 100 == 1) && !mjCompleteNoChow(List.of(c), need) && dragons == 0;
        final fan = (selfDraw ? 1 : 0) + (closed ? 1 : 0) + (allPungs ? 3 : 0) + (full ? 7 : (half ? 3 : 0)) + (seven ? 4 : 0) + dragons + sw + pw + own + (fl.isEmpty ? 1 : 0) + (allChows ? 1 : 0);
        return fan >= 1 ? fan : -1;
      default:
        // Riichi: en az bir yaku gerekir; dora yaku sayılmaz.
        var han = 0;
        if (inRiichi(s, p)) han++;
        if (inRiichi(s, p) && s.vars.length > 13 && (s.vars[13] >> p) & 1 == 1) han++; // ippatsu
        if (selfDraw && s.vars.length > 14 && s.vars[14] == 1) han++; // rinshan kaihou
        if (closed && selfDraw) han++;
        final win = extra ?? (s.vars[6] > 0 ? s.vars[6] - 1 : null);
        if (!seven && codes(s, p).isEmpty && win != null && pinfu(c, mjKind(win), s, p)) han++;
        if (simples) han++;
        han += dragons + sw + pw;
        if (seven) han += 2;
        if (full) han += closed ? 6 : 5;
        if (half) han += closed ? 3 : 2;
        // Son taşla kazanma: haitei (kendi çekiş) / houtei (atık).
        if (s.piles[0].length <= 14) han++;
        // Dağılıma bağlı yaku'lar: en değerli dağılım.
        var best = 0;
        if (seven) {
          if (all.every((v) => v == 0) == false && [for (var k = 0; k < 34; k++) if (all[k] > 0) k].every(mjTerminalOrHonor)) best = 2; // honroutou
        } else {
          final open = [
            for (final code in codes(s, p)) (code % 100 == 1 ? 1 : 2, code ~/ 100, code % 100 == 4),
          ];
          final winK = win == null ? -1 : mjKind(win);
          for (final (pair, closedSets) in riichiDecompositions(List.of(c), 4 - openSets(s, p))) {
            final sets = [...open, for (final (t, k) in closedSets) (t, k, true)];
            best = math.max(best, _riichiShapeHan(sets, pair, closed: closed, selfDraw: selfDraw, winK: winK));
          }
        }
        han += best;
        if (dragons == 3) han = math.max(han, 13); // daisangen (yakuman)
        if (han == 0) return -1;
        return han + all[s.vars[3]];
    }
  }

  /// Kapalı taşların bütün (çift, gruplar) dağılımları; grup: (1 sıralı / 2
  /// üçlü, başlangıç türü).
  static List<(int, List<(int, int)>)> riichiDecompositions(List<int> c, int need) {
    final out = <(int, List<(int, int)>)>[];
    final cur = <(int, int)>[];
    void sets(int left, int pair) {
      var f = -1;
      for (var k = 0; k < 34; k++) {
        if (c[k] > 0) {
          f = k;
          break;
        }
      }
      if (f < 0) {
        if (left == 0) out.add((pair, List.of(cur)));
        return;
      }
      if (left == 0) return;
      if (c[f] >= 3) {
        c[f] -= 3;
        cur.add((2, f));
        sets(left - 1, pair);
        cur.removeLast();
        c[f] += 3;
      }
      if (mjSuited(f) && f % 9 <= 6 && c[f + 1] > 0 && c[f + 2] > 0) {
        c[f]--;
        c[f + 1]--;
        c[f + 2]--;
        cur.add((1, f));
        sets(left - 1, pair);
        cur.removeLast();
        c[f]++;
        c[f + 1]++;
        c[f + 2]++;
      }
    }

    for (var k = 0; k < 34; k++) {
      if (c[k] < 2) continue;
      c[k] -= 2;
      sets(need, k);
      c[k] += 2;
    }
    return out;
  }

  /// Bir dağılımın yaku han'ı (EMA Riichi): iipeikou/ryanpeikou, ittsu,
  /// sanshoku (sıralı ve üçlü), toitoi, sanankou, chanta, junchan, honroutou,
  /// shousangen. Sets: (tür 1 sıralı / 2 üçlü-dörtlü, başlangıç, kapalı).
  int _riichiShapeHan(List<(int, int, bool)> sets, int pair, {required bool closed, required bool selfDraw, required int winK}) {
    var han = 0;
    final chows = [for (final x in sets) if (x.$1 == 1) x.$2];
    final pungs = [for (final x in sets) if (x.$1 == 2) x];
    if (closed) {
      final cnt = <int, int>{};
      for (final k in chows) {
        cnt[k] = (cnt[k] ?? 0) + 1;
      }
      final twins = cnt.values.fold<int>(0, (a, v) => a + v ~/ 2);
      if (twins >= 2) {
        han += 3; // ryanpeikou
      } else if (twins == 1) {
        han += 1; // iipeikou
      }
    }
    for (var suit = 0; suit < 3; suit++) {
      if ([0, 3, 6].every((o) => chows.contains(suit * 9 + o))) {
        han += closed ? 2 : 1; // ittsu
        break;
      }
    }
    for (var n = 0; n < 7; n++) {
      if ([0, 9, 18].every((o) => chows.contains(o + n))) {
        han += closed ? 2 : 1; // sanshoku doujun
        break;
      }
    }
    for (var n = 0; n < 9; n++) {
      if ([0, 9, 18].every((o) => pungs.any((x) => x.$2 == o + n))) {
        han += 2; // sanshoku doukou
        break;
      }
    }
    if (chows.isEmpty) han += 2; // toitoi
    // Kapalı üçlüler: atıkla tamamlanan üçlü (kazanan taş başka yerde değilse) açık sayılır.
    var concealedPungs = pungs.where((x) => x.$3).length;
    if (!selfDraw && winK >= 0 && pungs.any((x) => x.$3 && x.$2 == winK) && pair != winK && !chows.any((k) => winK >= k && winK <= k + 2)) concealedPungs--;
    if (concealedPungs >= 3) han += 2; // sanankou
    bool term(int k) => mjTerminalOrHonor(k);
    final groupsTH = [for (final k in chows) term(k) || term(k + 2), for (final x in pungs) term(x.$2), term(pair)];
    final hasHonor = pair >= 27 || pungs.any((x) => x.$2 >= 27);
    if (groupsTH.every((v) => v)) {
      if (chows.isEmpty) {
        han += 2; // honroutou
      } else if (hasHonor) {
        han += closed ? 2 : 1; // chanta
      } else {
        han += closed ? 3 : 2; // junchan
      }
    }
    final dragonPungs = pungs.where((x) => x.$2 >= 31).length;
    if (dragonPungs == 2 && pair >= 31) han += 2; // shousangen
    return han;
  }

  /// Pinfu: kapalı el, dört sıralı + yakuhai olmayan çift ve iki yönlü
  /// (ryanmen) bekleyiş. [c] 14 taşlık elin sayıları, [win] kazandıran tür.
  bool pinfu(List<int> c, int win, TableState s, int p) {
    for (var k = 0; k < 34; k++) {
      if (c[k] < 2) continue;
      if (k >= 31 || k == 27 + seatWind(s, p) || k == 27 + roundWind.clamp(0, 3)) continue;
      final x = List.of(c);
      x[k] -= 2;
      final starts = <int>[];
      var ok = true;
      for (var i = 0; i < 34 && ok; i++) {
        while (x[i] > 0) {
          if (i >= 27 || i % 9 > 6 || x[i + 1] == 0 || x[i + 2] == 0) {
            ok = false;
            break;
          }
          x[i]--;
          x[i + 1]--;
          x[i + 2]--;
          starts.add(i);
        }
      }
      if (!ok) continue;
      if (starts.any((st) => (win == st && st % 9 != 6) || (win == st + 2 && st % 9 != 0))) return true;
    }
    return false;
  }

  /// Oyuncunun beklediği türler (yaku aranmaz).
  List<int> waits(TableState s, int p) {
    final c = counts(s.hands[p]);
    final need = 4 - openSets(s, p);
    return [
      for (var k = 0; k < 34; k++)
        if (c[k] < 4 && !(style == MahjongStyle.sanma && k >= 19 && k <= 25))
          if (mjComplete(List.of(c)..[k] += 1, need) ||
              (openSets(s, p) == 0 && (mjSevenPairs(List.of(c)..[k] += 1) || (riichiLike && mjKokushi(List.of(c)..[k] += 1)))))
            k
    ];
  }

  /// Furiten (Riichi): bekleyişlerinden biri kendi attıkları arasındaysa ya
  /// da ron fırsatını geçtiyse atılan taşla kazanamaz (kendi çekişiyle olur).
  bool furiten(TableState s, int p) {
    if (!riichiLike) return false;
    if (s.vars.length > 10 && ((s.vars[9] >> p) & 1 == 1 || (s.vars[10] >> p) & 1 == 1)) return true;
    final i = riverBase + p;
    if (i >= s.piles.length || s.piles[i].isEmpty) return false;
    final mine = {for (final t in s.piles[i]) mjKind(t)};
    return waits(s, p).any(mine.contains);
  }

  /// Atıldığında elin bir taş eksik (tenpai) kalıp kalmadığı.
  bool _tenpaiAfter(TableState s, int p, KCard discard) {
    final rest = [...s.hands[p]]..remove(discard);
    final c = counts(rest);
    final need = 4 - openSets(s, p);
    for (var k = 0; k < 34; k++) {
      if (style == MahjongStyle.sanma && k >= 19 && k <= 25) continue;
      if (c[k] >= 4) continue;
      c[k]++;
      final ok = mjComplete(List.of(c), need) || (openSets(s, p) == 0 && (mjSevenPairs(c) || (riichiLike && mjKokushi(c))));
      c[k]--;
      if (ok) return true;
    }
    return false;
  }

  @override
  List<TAction> legalActions(TableState s) {
    if (s.over) return const [];
    final p = s.turn;
    final h = s.hands[p];
    switch (s.vars[0]) {
      case 0:
        return const [TAction(1)];
      case 1:
        final out = <TAction>[];
        // Pung/chow ile alınan taştan sonra kazanılamaz ve kong açılamaz: önce
        // bir taş atılır (alınan taşla kazanmak ancak ron sorusunda olur).
        final claimed = s.vars.length > 11 && s.vars[11] == 1;
        if (!claimed && winValue(s, p, null, selfDraw: true) > 0) out.add(const TAction(9));
        final c = counts(h);
        if (!inRiichi(s, p) && !claimed) {
          for (var k = 0; k < 34; k++) {
            if (c[k] == 4) out.add(TAction(7, h.where((t) => mjKind(t) == k).toList()));
          }
          for (final code in codes(s, p)) {
            if (code % 100 == 2 && c[code ~/ 100] > 0) out.add(TAction(8, [h.firstWhere((t) => mjKind(t) == code ~/ 100)]));
          }
        }
        final last = s.vars[6] - 1;
        final locked = inRiichi(s, p) && h.contains(last);
        final seen = <int>{};
        for (final t in h) {
          if (locked && t != last) continue;
          if (!seen.add(mjKind(t))) continue;
          if (riichiLike && !inRiichi(s, p) && concealed(s, p) && s.piles[0].length > 18 && _tenpaiAfter(s, p, t)) out.add(TAction(6, [t]));
          out.add(TAction(0, [t]));
        }
        return out;
      case 2:
        return [const TAction(2), const TAction(9)];
      case 3:
        final t = s.piles[1].last;
        final k = mjKind(t);
        final mine = h.where((x) => mjKind(x) == k).toList();
        return [
          const TAction(2),
          if (mine.length >= 2) TAction(3, mine.take(2).toList()),
          if (mine.length >= 3) TAction(4, mine.take(3).toList()),
        ];
      default:
        final k = mjKind(s.piles[1].last);
        final out = <TAction>[const TAction(2)];
        KCard? find(int kind) {
          for (final x in h) {
            if (mjKind(x) == kind) return x;
          }
          return null;
        }

        for (final st in [k - 2, k - 1, k]) {
          if (st < 0 || st ~/ 9 != k ~/ 9 || st % 9 > 6 || !mjSuited(k)) continue;
          final need = [for (var j = st; j < st + 3; j++) if (j != k) j];
          final a = find(need[0]), b = find(need[1]);
          if (a != null && b != null) out.add(TAction(5, [a, b], st));
        }
        return out;
    }
  }

  /// Atılan taşı alabilecek ilk oyuncuya geç; kimse yoksa sıradaki çeker.
  void _nextClaim(TableState s) {
    final d = s.vars[1];
    final t = s.piles[1].last;
    final k = mjKind(t);
    while (s.vars[0] >= 2 && s.vars[0] <= 4) {
      final phase = s.vars[0];
      for (var off = s.vars[2] + 1; off < seats; off++) {
        final p = (d + off) % seats;
        bool can;
        if (phase == 2) {
          can = winValue(s, p, t, selfDraw: false) > 0 && !furiten(s, p);
        } else if (phase == 3) {
          can = !inRiichi(s, p) && s.hands[p].where((x) => mjKind(x) == k).length >= 2;
        } else {
          can = off == 1 && (!riichiLike || style == MahjongStyle.riichi) && !inRiichi(s, p);
          if (can) {
            s.turn = p;
            s.vars[2] = off;
            can = legalActions(s).length > 1;
          }
        }
        if (can) {
          s.turn = p;
          s.vars[2] = off;
          return;
        }
      }
      s.vars[2] = 0;
      if (phase == 2) {
        s.vars[0] = 3;
      } else if (phase == 3) {
        s.vars[0] = style == MahjongStyle.sanma ? 5 : 4;
      } else {
        s.vars[0] = 5;
      }
    }
    // Kimse almadı: sıradaki oyuncu çeker.
    s.turn = (d + 1) % seats;
    s.vars[0] = 0;
  }

  @override
  void apply(TableState s, TAction a) {
    final p = s.turn;
    final h = s.hands[p];
    s.lastSeat = p;
    s.last = a;
    switch (a.kind) {
      case 1:
        if (!_draw(s, p)) {
          s.over = true; // duvar bitti: berabere
          return;
        }
        h.sort();
        s.vars[0] = 1;
      case 0 || 6:
        final t = a.cards.first;
        h.remove(t);
        s.piles[1].add(t);
        if (riverBase + p < s.piles.length) s.piles[riverBase + p].add(t);
        s.vars[9] &= ~(1 << p);
        if (s.vars.length > 11) s.vars[11] = 0;
        if (s.vars.length > 14) {
          s.vars[14] = 0;
          // İppatsu: riichi atışında açılır, kendi bir sonraki atışında kapanır.
          s.vars[13] = a.kind == 6 ? s.vars[13] | (1 << p) : s.vars[13] & ~(1 << p);
        }
        if (a.kind == 6) s.vars[4] |= 1 << p;
        s.vars[1] = p;
        s.vars[2] = 0;
        s.vars[0] = 2;
        _nextClaim(s);
      case 9:
        if (s.vars[0] == 1) {
          final v = winValue(s, p, null, selfDraw: true);
          if (riichiLike && s.vars.length > 12 && s.vars[6] > 0) s.vars[12] = riichiFu(s, p, s.vars[6] - 1, selfDraw: true);
          _win(s, p, -1, v);
        } else {
          final t = s.piles[1].removeLast();
          final v = winValue(s, p, t, selfDraw: false);
          h.add(t);
          if (riichiLike && s.vars.length > 12) s.vars[12] = riichiFu(s, p, t, selfDraw: false);
          _win(s, p, s.vars[1], v);
        }
      case 2:
        // Ron fırsatını geçen furiten olur (riichi'deyse el sonuna kadar).
        if (s.vars[0] == 2 && riichiLike) {
          s.vars[9] |= 1 << p;
          if (inRiichi(s, p)) s.vars[10] |= 1 << p;
        }
        _nextClaim(s);
      case 3 || 4 || 5:
        final t = s.piles[1].removeLast();
        for (final x in a.cards) {
          h.remove(x);
        }
        final group = [...a.cards, t]..sort();
        s.piles[exposedBase + p].addAll(group);
        final k = mjKind(t);
        codes(s, p).add(a.kind == 5 ? a.target * 100 + 1 : k * 100 + (a.kind == 4 ? 3 : 2));
        s.turn = p;
        s.vars[0] = 1;
        if (a.kind != 4 && s.vars.length > 11) s.vars[11] = 1;
        if (s.vars.length > 14) s.vars[13] = 0; // alım ippatsu'yu bozar
        if (a.kind == 4 && !_draw(s, p)) {
          s.over = true;
          return;
        }
        if (a.kind == 4 && s.vars.length > 14) s.vars[14] = 1;
        h.sort();
      case 7 || 8:
        for (final x in a.cards) {
          h.remove(x);
        }
        s.piles[exposedBase + p].addAll(a.cards);
        final k = mjKind(a.cards.first);
        final cs = codes(s, p);
        if (a.kind == 7) {
          cs.add(k * 100 + 4);
        } else {
          final i = cs.indexOf(k * 100 + 2);
          cs[i] = k * 100 + 3;
        }
        if (s.vars.length > 14) s.vars[13] = 0;
        if (!_draw(s, p)) {
          s.over = true;
          return;
        }
        if (s.vars.length > 14) s.vars[14] = 1; // rinshan
        h.sort();
    }
  }

  void _win(TableState s, int p, int from, int v) {
    s.over = true;
    s.vars[5] = p + 1;
    s.vars[8] = from < 0 ? 1 : 0;
    final pts = v < 1 ? 1 : v;
    if (from < 0) {
      for (var o = 0; o < seats; o++) {
        if (o == p) continue;
        s.scores[o] -= pts;
        s.scores[p] += pts;
      }
    } else {
      s.scores[from] -= pts * (seats - 1);
      s.scores[p] += pts * (seats - 1);
    }
  }

  @override
  String actionLabel(TAction a, String lang) => switch (a.kind) {
        1 => kt(lang, 'drawStock'),
        2 => kt(lang, 'pass'),
        3 => kt(lang, 'pung'),
        4 || 7 || 8 => kt(lang, 'kong'),
        5 => '${kt(lang, 'chow')} ${a.target % 9 + 1}-${a.target % 9 + 3}',
        6 => 'Riichi',
        9 => '${kt(lang, 'finish')} ✓',
        _ => '→',
      };

  @override
  bool isCardPlay(TAction a) => a.kind == 0;

  /// Koltuğun yapay zekâ ustalığı.
  int skillOf(int seat) => seat == 0 ? 2 : skill;

  /// Yapay zekâ: [MahjongBrain] (shanten + ukeire, yaku planı, savunma).
  /// Oyuncunun koltuğu (ipucu, doğrulama) her zaman en güçlü düzeyle oynar.
  @override
  TAction quick(TableState s, SeededRandom r) {
    final p = s.turn;
    final h = s.hands[p];
    final brain = MahjongBrain(this, s, p, skillOf(p));
    switch (s.vars[0]) {
      case 0:
        return const TAction(1);
      case 2:
        return const TAction(9);
      case 1:
        if (!(s.vars.length > 11 && s.vars[11] == 1) && winValue(s, p, null, selfDraw: true) > 0) return const TAction(9);
        final last = s.vars[6] - 1;
        final locked = inRiichi(s, p) && h.contains(last);
        if (locked) return TAction(0, [last]);
        final (k, sh, _) = brain.bestDiscard(r);
        final tile = h.lastWhere((t) => mjKind(t) == k);
        if (sh == 0 && riichiLike && !inRiichi(s, p) && concealed(s, p) && s.piles[0].length > 18 && _tenpaiAfter(s, p, tile)) {
          return TAction(6, [tile]);
        }
        return TAction(0, [tile]);
    }
    final l = legalActions(s);
    if (l.length == 1) return l.first;
    final t = s.piles[1].last;
    for (final a in l.reversed) {
      if (a.kind == 2) continue;
      if (brain.wantsCall(a, t)) return a;
    }
    return const TAction(2);
  }

  static const _windGlyph = ['東', '南', '西', '北'];

  @override
  String status(TableState s, String lang) {
    final sw = _windGlyph[seatWind(s, 0)];
    final dora = riichiLike ? '  ·  Dora ${s.vars[3] < 27 ? '${s.vars[3] % 9 + 1}' : '★'}' : '';
    return '${_windGlyph[roundWind.clamp(0, 3)]}/$sw$dora  ·  🀫 ${s.piles[0].length}';
  }
}
