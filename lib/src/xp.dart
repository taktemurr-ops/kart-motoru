/// Oyuncu deneyimi bağlantıları (EK6): ekran okuyucu adları, sürükleyerek
/// oynama, rakip gücü, oyun hızı, hamle kaydı ve sesli komut — kart ve taş
/// masalarının ortak yardımcıları.
library;

import 'package:flutter/material.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/experience/a11y.dart';
import 'package:studio_core/experience/replay.dart';

import 'cards.dart';
import 'tile_painter.dart';

/// Motor renk sırası (maça, kupa, karo, sinek) → erişilebilirlik rengi.
Suit a11ySuit(KCard c) => const [Suit.spades, Suit.hearts, Suit.diamonds, Suit.clubs][suitOf(c) % 4];

/// Kartın ya da taşın ekran okuyucu adı (33 dil). [tileStyle] taş masaları için.
String pieceName(PlayContext ctx, KCard c, {int tileStyle = kTileCard}) {
  final l = ctx.extras.labels;
  switch (tileStyle) {
    case kTileOkey:
      if (isOkeyFalseJoker(c)) return l.tile(0, 0, fakeOkey: true);
      // Çizim sırası sarı, mavi, siyah, kırmızı; ad tablosu kırmızı, mavi, siyah, sarı.
      return l.tile(const [3, 1, 2, 0][okeyColor(c)], okeyNumber(c));
    case kTileDomino:
      return '${dominoA(c)} | ${dominoB(c)}';
  }
  if (isJokerCard(c)) return l.joker();
  if (c >= 2000 || c < 0) return rankLabel(rankOf(c));
  return l.card(a11ySuit(c), rankOf(c));
}

/// Birden çok kartın adı ("Kupa 7, Kupa 8").
String piecesName(PlayContext ctx, Iterable<KCard> cs, {int tileStyle = kTileCard}) =>
    cs.map((c) => pieceName(ctx, c, tileStyle: tileStyle)).join(', ');

/// Bölümün rakip ustalığını ([base] benzetim sayısı) oyuncu ayarındaki
/// rakip gücüne göre ölçekler: 0,85 olağan güç, 0,55 rahat, 1,0 en güçlü.
int strengthSamples(PlayContext ctx, int base) {
  final f = ctx.extras.botStrength / 0.85;
  if (base <= 0) return f > 1.05 ? 4 : 0;
  return (base * f).round().clamp(f < 0.75 ? 0 : 1, base * 2);
}

/// Sezgisel botların ustalık düzeyi (1..10) rakip gücüyle kaydırılır.
int strengthSkill(PlayContext ctx, int skill) => (skill * ctx.extras.botStrength / 0.85).round().clamp(1, 10);

/// Bot bekleme süresi: hareketi azaltma ve oyun hızı ayarıyla.
Duration paced(PlayContext ctx, Duration base) {
  final d = ctx.reducedMotion && base > const Duration(milliseconds: 150) ? const Duration(milliseconds: 150) : base;
  return ctx.extras.delay(d);
}

/// Hamle kaydı (tekrar izleme ve koç). [played]/[best] motor ölçeğinde.
void recordMove(PlayContext ctx,
    {required int seat,
    required String move,
    required String label,
    double? played,
    double? best,
    String? bestLabel,
    String? tip}) {
  ctx.extras.recorder.record(MoveRecord(
      seat: seat, move: move, label: label, played: played, best: best, bestLabel: bestLabel, tip: tip));
}

/// Eldeki oynanabilir kart: ekran okuyucu adı + dokunma + (ayar açıksa)
/// masaya sürükleme. Sürükleme bırakılınca [onPlay] çağrılır.
class PlayablePiece extends StatelessWidget {
  final PlayContext ctx;
  final KCard card;
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;
  const PlayablePiece(
      {super.key,
      required this.ctx,
      required this.card,
      required this.label,
      required this.enabled,
      required this.onTap,
      required this.child});

  @override
  Widget build(BuildContext context) {
    final tap = GestureDetector(onTap: onTap, child: child);
    final body = enabled && ctx.extras.dragToPlay
        ? Draggable<KCard>(
            data: card,
            feedback: Material(color: Colors.transparent, child: Transform.scale(scale: 1.08, child: child)),
            childWhenDragging: Opacity(opacity: 0.25, child: child),
            child: tap,
          )
        : tap;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: body,
    );
  }
}

/// Sürüklenen kartın bırakılacağı alan (masanın ortası). Kart üstündeyken
/// alan hafifçe parlar.
class PlayDropZone extends StatelessWidget {
  final bool Function(KCard c) accepts;
  final void Function(KCard c) onDrop;
  final Widget child;
  const PlayDropZone({super.key, required this.accepts, required this.onDrop, required this.child});

  @override
  Widget build(BuildContext context) => DragTarget<KCard>(
        onWillAcceptWithDetails: (d) => accepts(d.data),
        onAcceptWithDetails: (d) => onDrop(d.data),
        builder: (context, cand, _) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: cand.isEmpty ? Colors.transparent : Colors.white.withValues(alpha: 0.10),
            border: cand.isEmpty ? null : Border.all(color: Colors.white.withValues(alpha: 0.55), width: 2),
          ),
          child: child,
        ),
      );
}

/// Sesli komuttaki kartı eldeki kartla eşleştirir (renk ve değer; As 1).
KCard? voiceCard(VoiceCommand cmd, Iterable<KCard> hand) {
  final s = cmd.suit, r = cmd.rank;
  if (s == null || r == null) return null;
  for (final c in hand) {
    if (c < 2000 && !isJokerCard(c) && a11ySuit(c) == s && rankOf(c) == r) return c;
  }
  return null;
}
