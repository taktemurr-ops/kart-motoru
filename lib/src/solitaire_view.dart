import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:studio_core/app/game_skin.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/app/services/audio.dart';
import 'package:studio_core/core/game_rules.dart';
import 'package:studio_core/core/strings.dart';

import 'card_painter.dart';
import 'table_theme.dart';
import 'cards.dart';
import 'solitaire_engine.dart';
import 'solitaire_rules.dart';
import 'studio_chrome.dart';

/// Ekrandaki bir kart.
class _Placed {
  final KCard card;
  final int pile, index;
  final Rect rect;
  final bool up;
  const _Placed(this.card, this.pile, this.index, this.rect, this.up);
}

/// Bütün solitaire oyunlarının ortak oyun ekranı: sürükle-bırak, dokun-gönder,
/// ipucu, geri al, otomatik bitirme.
class SolitaireView extends StatefulWidget {
  final PlayContext ctx;
  const SolitaireView({super.key, required this.ctx});

  @override
  State<SolitaireView> createState() => _SolitaireViewState();
}

class _SolitaireViewState extends State<SolitaireView> {
  late SolLevel level;
  late SolGame game;
  int _seconds = 0, _hints = 0, _undos = 0;
  Timer? _timer;
  bool _ended = false;
  SolMove? _hint;

  // Sürükleme
  int _dragPile = -1, _dragIndex = -1;
  Offset _dragDelta = Offset.zero;
  Offset? _dragStart;

  // Son yerleşim (dokunma testi için)
  List<_Placed> _placed = const [];
  List<Rect> _slots = const [];
  double _cw = 40;

  PlayContext get ctx => widget.ctx;
  SolitaireVariant get v => level.variant;

  @override
  void initState() {
    super.initState();
    level = (ctx.generated as GeneratedLevel<SolLevel>).puzzle;
    final snap = ctx.resume['snap'];
    game = snap is String ? SolGame.restore(v, level.start, snap) : SolGame(v, level.start);
    _seconds = (ctx.resume['secs'] as num?)?.toInt() ?? 0;
    _hints = (ctx.resume['hints'] as num?)?.toInt() ?? 0;
    _undos = (ctx.resume['undos'] as num?)?.toInt() ?? 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_ended && mounted) setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _persist() => ctx.saveResume({'snap': game.serialize(), 'secs': _seconds, 'hints': _hints, 'undos': _undos});

  CardStyle get _style => kartCardStyle(context, ctx);

  // ---- yerleşim ----

  void _layoutFor(Size size) {
    final l = v.layout;
    // Kart genişliği: genişliğe sığsın; yükseklikte fan için pay kalsın.
    _cw = math.min(size.width / v.boardWidth, size.height / (v.boardHeight + 2.2));
    final cw = _cw, ch = cw * 1.4;
    final ox = (size.width - v.boardWidth * cw) / 2;
    final s = game.s;
    final placed = <_Placed>[];
    final slots = <Rect>[];
    for (var p = 0; p < l.length; p++) {
      final spec = l[p];
      final base = Rect.fromLTWH(ox + spec.x * cw, spec.y * cw, cw, ch);
      slots.add(base);
      final cards = s.piles[p];
      if (cards.isEmpty) continue;
      switch (spec.fan) {
        case Fan.none:
          // Yalnızca üstteki iki kart (animasyon için) yeter; hepsini aynı yere koy.
          for (var i = 0; i < cards.length; i++) {
            placed.add(_Placed(cards[i], p, i, base, s.faceUp(p, i) && spec.kind != PileKind.stock));
          }
        case Fan.right:
          final step = cw * 0.3;
          for (var i = 0; i < cards.length; i++) {
            placed.add(_Placed(cards[i], p, i, base.shift(Offset(step * i, 0)), s.faceUp(p, i)));
          }
        case Fan.rightLast3:
          final first = math.max(0, cards.length - 3);
          for (var i = 0; i < cards.length; i++) {
            final k = math.max(0, i - first);
            placed.add(_Placed(cards[i], p, i, base.shift(Offset(cw * 0.32 * k, 0)), true));
          }
        case Fan.down:
          final avail = size.height - base.top - ch - 4;
          final downN = math.min(s.down[p], cards.length);
          final upN = cards.length - downN;
          var dStep = ch * 0.12, uStep = ch * 0.27;
          final need = downN * dStep + math.max(0, upN - 1) * uStep;
          if (need > avail && need > 0) {
            final k = avail / need;
            dStep *= k;
            uStep *= k;
          }
          var y = base.top;
          for (var i = 0; i < cards.length; i++) {
            placed.add(_Placed(cards[i], p, i, Rect.fromLTWH(base.left, y, cw, ch), s.faceUp(p, i)));
            y += i < downN ? dStep : uStep;
          }
      }
    }
    _placed = placed;
    _slots = slots;
  }

  // ---- etkileşim ----

  _Placed? _hit(Offset pos) {
    for (var i = _placed.length - 1; i >= 0; i--) {
      if (_placed[i].rect.contains(pos)) return _placed[i];
    }
    return null;
  }

  int _slotAt(Offset pos) {
    for (var p = 0; p < _slots.length; p++) {
      if (_slots[p].contains(pos)) return p;
    }
    return -1;
  }

  void _after(bool moved, {bool toFoundation = false}) {
    if (!moved) {
      ctx.sfx(Sfx.error);
      return;
    }
    ctx.sfx(toFoundation ? Sfx.clear : Sfx.place);
    setState(() => _hint = null);
    _persist();
    if (game.won) {
      ctx.sfx(Sfx.win);
      _end();
    } else if (game.stuck) {
      _end();
    }
  }

  bool _isFoundation(int p) => v.layout[p].kind == PileKind.foundation;

  void _tap(Offset pos) {
    if (_ended) return;
    final slot = _slotAt(pos);
    final hit = _hit(pos);
    final stockPile = v.layout.indexWhere((s) => s.kind == PileKind.stock);
    if ((hit != null && hit.pile == stockPile) || (hit == null && slot == stockPile && stockPile >= 0)) {
      _after(game.play(const SolMove.stock()));
      return;
    }
    if (hit == null) return;
    if (!v.canPick(game.s, hit.pile, hit.index)) {
      // Bazı türlerde (Golf, Piramit) dokunulan kart tek başına hedefsizdir.
      ctx.sfx(Sfx.error);
      return;
    }
    final targets = v.tapTargets(game.s, hit.pile, hit.index);
    if (targets.isEmpty) {
      ctx.sfx(Sfx.error);
      return;
    }
    final to = targets.first;
    _after(game.play(SolMove(hit.pile, hit.index, to)), toFoundation: _isFoundation(to));
  }

  void _panStart(DragStartDetails d) {
    if (_ended) return;
    final hit = _hit(d.localPosition);
    if (hit == null || !v.canPick(game.s, hit.pile, hit.index)) return;
    setState(() {
      _dragPile = hit.pile;
      _dragIndex = hit.index;
      _dragStart = d.localPosition;
      _dragDelta = Offset.zero;
    });
  }

  void _panUpdate(DragUpdateDetails d) {
    if (_dragPile < 0) return;
    setState(() => _dragDelta = d.localPosition - _dragStart!);
  }

  void _panEnd(DragEndDetails d) {
    if (_dragPile < 0) return;
    final from = _dragPile, index = _dragIndex;
    final head = _placed.firstWhere((p) => p.pile == from && p.index == index);
    final r = head.rect.shift(_dragDelta);
    var best = -1;
    var bestArea = 0.0;
    for (var p = 0; p < _slots.length; p++) {
      if (p == from || !v.canDrop(game.s, from, index, p)) continue;
      // Hedef bölge: yuva + yığındaki son kart.
      var zone = _slots[p];
      for (final c in _placed) {
        if (c.pile == p) zone = zone.expandToInclude(c.rect);
      }
      final inter = zone.intersect(r);
      if (inter.width <= 0 || inter.height <= 0) continue;
      final area = inter.width * inter.height;
      if (area > bestArea) {
        bestArea = area;
        best = p;
      }
    }
    setState(() {
      _dragPile = -1;
      _dragIndex = -1;
      _dragDelta = Offset.zero;
    });
    if (best >= 0) {
      _after(game.play(SolMove(from, index, best)), toFoundation: _isFoundation(best));
    } else if (_dragDelta.distance > 8) {
      ctx.sfx(Sfx.error);
    }
  }

  Future<void> _useHint() async {
    if (_ended || !await ctx.requestHint()) return;
    final h = game.hint();
    _hints++;
    setState(() => _hint = h);
    _persist();
  }

  Future<void> _autoFinish() async {
    while (mounted && !_ended && v.canAutoFinish(game.s)) {
      SolMove? next;
      for (final m in v.legalMoves(game.s)) {
        if (!m.isStock && _isFoundation(m.to)) {
          next = m;
          break;
        }
      }
      if (next == null) break;
      game.play(next);
      ctx.sfx(Sfx.place);
      setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 70));
    }
    _persist();
    if (game.won) {
      ctx.sfx(Sfx.win);
      _end();
    }
  }

  void _end() {
    if (_ended) return;
    _ended = true;
    _timer?.cancel();
    if (!game.won) ctx.sfx(Sfx.lose);
    final prog = v.progress(game.s);
    ctx.finish(RoundResult(
      won: game.won,
      score: prog * 10 + (game.won ? 500 + math.max(0, 600 - _seconds) : 0),
      stars: SolitaireRules.stars(won: game.won, hints: _hints, undos: _undos),
      seconds: _seconds,
      moves: game.moves,
      hintsUsed: _hints,
      undosUsed: _undos,
      gameStats: {'cards_home': prog, 'clean_wins': game.won && _hints == 0 ? 1 : 0},
    ));
  }

  @override
  Widget build(BuildContext context) => FeltTable(child: Builder(builder: _build));

  /// Baştan dağıt: aynı dağıtım ilk haline döner (sayaçlar sıfırlanır).
  void _restart() {
    setState(() {
      game = SolGame(v, level.start);
      _seconds = 0;
      _hints = 0;
      _undos = 0;
      _hint = null;
    });
    _persist();
  }

  void _undo() {
    setState(() {
      game.undo();
      _undos++;
      _hint = null;
    });
    _persist();
  }

  /// Zengin görsel paketli merkezin alt araç çubuğu (tasarımdaki gibi).
  Widget _toolbar() {
    Widget btn(IconData icon, String label, VoidCallback? on, {Color color = Colors.white}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Semantics(
              button: true,
              label: label,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: on,
                  child: Ink(
                    height: 74,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1C6A36), Color(0xFF0B3D1E)]),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 6, offset: const Offset(0, 3))],
                    ),
                    child: Opacity(
                      opacity: on == null ? 0.45 : 1,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(icon, color: color, size: 34),
                        const SizedBox(height: 2),
                        Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    final fin = v.canAutoFinish(game.s);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
      child: Row(children: [
        btn(Icons.add_rounded, Strings.tx(ctx.lang, 'Yeni', 'New'), _ended ? null : _restart),
        btn(Icons.lightbulb_rounded, ctx.t('hint'), _ended ? null : _useHint, color: const Color(0xFFFFC83A)),
        btn(Icons.undo_rounded, ctx.t('undo'), game.canUndo && !_ended ? _undo : null),
        btn(Icons.done_all_rounded, Strings.tx(ctx.lang, 'Bitir', 'Finish'), fin && !_ended ? _autoFinish : null),
      ]),
    );
  }

  Widget _build(BuildContext context) {
    final style = _style;
    final rich = GameSkin.current?.toolbar == true;
    return Column(children: [
      if (!rich) Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(children: [
          Expanded(
            child: Text(
                Strings.tx(ctx.lang, 'Yerine giden: {0} / {1}', 'Cards home: {0} / {1}', [v.progress(game.s), v.totalCards]),
                style: const TextStyle(color: kStudioText, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          const SizedBox(width: 6),
          StudioTag(icon: Icons.swap_horiz, text: '${game.moves}'),
          const SizedBox(width: 6),
          StudioTag(icon: Icons.timer_outlined, text: '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}'),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, cons) {
          final size = Size(cons.maxWidth - 8, cons.maxHeight);
          _layoutFor(size);
          final hintFrom = _hint;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition),
              onPanStart: _panStart,
              onPanUpdate: _panUpdate,
              onPanEnd: _panEnd,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: CustomPaint(painter: _SlotPainter(this))),
                for (final c in _placed)
                  () {
                    final dragging = _dragPile == c.pile && c.index >= _dragIndex && _dragIndex >= 0;
                    final r = dragging ? c.rect.shift(_dragDelta) : c.rect;
                    final hl = hintFrom != null &&
                        ((!hintFrom.isStock && hintFrom.from == c.pile && c.index == hintFrom.index) ||
                            (hintFrom.isStock && v.layout[c.pile].kind == PileKind.stock && c.index == game.s.piles[c.pile].length - 1));
                    return AnimatedPositioned(
                      key: ValueKey(c.card),
                      duration: dragging || ctx.reducedMotion ? Duration.zero : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      left: r.left,
                      top: r.top,
                      width: r.width,
                      height: r.height,
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _CardPainter(c.card, c.up, style, hl),
                        ),
                      ),
                    );
                  }(),
              ]),
            ),
          );
        }),
      ),
      if (rich) _toolbar() else Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          StudioRoundAction(onPressed: _ended ? null : _useHint, icon: Icons.lightbulb, tooltip: ctx.t('hint')),
          StudioRoundAction(
              onPressed: game.canUndo && !_ended
                  ? () {
                      setState(() {
                        game.undo();
                        _undos++;
                        _hint = null;
                      });
                      _persist();
                    }
                  : null,
              icon: Icons.undo,
              tooltip: ctx.t('undo')),
          if (v.canAutoFinish(game.s))
            StudioButton(
              expand: false,
              height: 48,
              fontSize: 16,
              onPressed: _ended ? null : _autoFinish,
              icon: Icons.done_all,
              label: Strings.tx(ctx.lang, 'Bitir', 'Finish'),
            ),
        ]),
      ),
    ]);
  }
}

class _SlotPainter extends CustomPainter {
  final _SolitaireViewState v;
  _SlotPainter(this.v);

  @override
  void paint(Canvas canvas, Size size) {
    final l = v.v.layout;
    final h = v._hint;
    for (var p = 0; p < v._slots.length; p++) {
      final spec = l[p];
      if (spec.kind == PileKind.free) continue;
      final r = v._slots[p];
      paintSlot(canvas, r,
          label: spec.kind == PileKind.stock ? '↻' : spec.label, suit: spec.suitHint);
      if (h != null && !h.isStock && h.to == p) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(r.inflate(3), Radius.circular(r.width * 0.12)),
            Paint()
              ..color = const Color(0xFFFFC53D)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _CardPainter extends CustomPainter {
  final KCard card;
  final bool up;
  final CardStyle style;
  final bool highlight;
  _CardPainter(this.card, this.up, this.style, this.highlight);

  @override
  void paint(Canvas canvas, Size size) =>
      paintCard(canvas, Offset.zero & size, card, faceUp: up, style: style, highlight: highlight);

  @override
  bool shouldRepaint(covariant _CardPainter o) => o.card != card || o.up != up || o.highlight != highlight || o.style != style;
}
