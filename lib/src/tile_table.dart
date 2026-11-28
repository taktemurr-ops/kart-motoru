part of 'table_view.dart';

// Mahjong ve Domino masaları: oyuncunun koltuğundan bakılan masa, çevresinde
// rakipler (avatar, ad, taş sayısı, sıra halkası). Mahjong'da her oyuncunun
// önünde kendi atık "nehri" ve açtığı perler, ortada duvar/rüzgâr/dora;
// Domino'da ortada yılan gibi kıvrılan taş sırası ve iki uç.

_TileTheme _seatThemeFor(TableRules r) {
  if (r is MahjongRules) {
    return switch (r.style) {
      // Riichi: lacivert otomatik masa çuhası, siyah kenar.
      MahjongStyle.riichi => const _TileTheme([Color(0xFF2D5C8F), Color(0xFF1E436C), Color(0xFF0F2540)],
          [Color(0xFF3A3A40), Color(0xFF141417)], [Color(0xFF0E1420), Color(0xFF05080E)], Color(0xFFCFE3FF), 1, '東'),
      // Hong Kong: kırmızı lake kenar, koyu kırmızı çuha.
      MahjongStyle.hongKong => const _TileTheme([Color(0xFF8E2A2A), Color(0xFF6B1C1C), Color(0xFF3E0E0E)],
          [Color(0xFFB8862B), Color(0xFF6B4A12)], [Color(0xFF200A0A), Color(0xFF0E0404)], Color(0xFFFFE0A8), 2, '發'),
      // Üç kişilik: turkuaz çuha.
      MahjongStyle.sanma => const _TileTheme([Color(0xFF1F8A8A), Color(0xFF146565), Color(0xFF0A3B3B)],
          [Color(0xFF8B5A2B), Color(0xFF4A2C10)], [Color(0xFF0C1C1C), Color(0xFF040C0C)], Color(0xFFCFFFF8), 1, '三'),
      // Klasik: yeşim yeşili çuha, kırmızı lake kenar.
      _ => const _TileTheme([Color(0xFF2E8A5E), Color(0xFF1F6A47), Color(0xFF0E3E28)],
          [Color(0xFFA8322D), Color(0xFF5E1512)], [Color(0xFF101C16), Color(0xFF050B08)], Color(0xFFE6FFD8), 0, '中'),
    };
  }
  if (r is PartnerDominoRules) {
    // Eşli domino: kahve masası, koyu meşe, ×× süsü yok.
    return const _TileTheme([Color(0xFF5C6E7E), Color(0xFF42515E), Color(0xFF26313A)],
        [Color(0xFFB07A44), Color(0xFF62401E)], [Color(0xFF141A20), Color(0xFF080B0E)], Color(0xFFE5F0FA), 1, '');
  }
  // Domino: ardıç ağacı rengi masa, açık çuha yok: ahşap yüzey.
  return const _TileTheme([Color(0xFF9A6A3C), Color(0xFF7A5029), Color(0xFF4E3016)],
      [Color(0xFF3E2410), Color(0xFF1E1006)], [Color(0xFF1A120A), Color(0xFF0A0603)], Color(0xFFFFE6C4), 0, '');
}

class _TileP extends CustomPainter {
  final KCard t;
  final int style;
  final bool up, hl, dim;
  final CardStyle cs;
  final double turns; // 0 dik, 1 saat yönünde çeyrek, -1 tersine
  _TileP(this.t, this.style, this.up, this.cs, {this.hl = false, this.dim = false, this.turns = 0});

  @override
  void paint(Canvas canvas, Size size) {
    if (turns == 0) {
      paintTile(canvas, Offset.zero & size, t, style,
          faceUp: up, backA: cs.backA, backB: cs.backB, highlight: hl, dim: dim, colorBlind: cs.colorBlind);
      return;
    }
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(turns * math.pi / 2);
    final r = Rect.fromCenter(center: Offset.zero, width: size.height, height: size.width);
    paintTile(canvas, r, t, style, faceUp: up, backA: cs.backA, backB: cs.backB, highlight: hl, dim: dim, colorBlind: cs.colorBlind);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TileP o) => o.t != t || o.up != up || o.hl != hl || o.dim != dim || o.turns != turns || o.cs != cs;
}

extension _SeatTable on _TableViewState {
  Widget _tt(KCard t, double w, {bool up = true, bool hl = false, bool dim = false}) => SizedBox(
        width: w,
        height: w * rules.tileAspect,
        child: CustomPaint(painter: _TileP(t, rules.tileStyle, up, _style, hl: hl, dim: dim)),
      );

  /// Yer adı ve taş sayısıyla koltuk (avatar + etiket).
  Widget _ttSeat(int seat, {double maxW = 120, String? extra}) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _okAvatar(seat, maxW < 90 ? 34 : 40),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _seatInk[_rel(seat) % 4].withValues(alpha: 0.8), width: 1.2),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_okName(seat),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: rules.tileStyle == kTileDomino ? 8 : 11,
                  height: 15,
                  child: CustomPaint(painter: _TileP(rules.tileStyle == kTileDomino ? 1000 : 2000, rules.tileStyle, false, _style)),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('${s.hands[seat].length}${extra == null ? '' : '  $extra'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ]),
            ]),
          ),
        ]),
      );

  Widget _ttStatus() {
    String text;
    if (s.over) {
      text = okt(_lang, 'handOver');
    } else if (_isLocal(s.turn) && s.turn == me && !_cover) {
      text = rules.status(s, _lang);
      text = text.isEmpty ? okt(_lang, 'turnOf', okt(_lang, 'you')) : '${okt(_lang, 'turnOf', okt(_lang, 'you'))}  ·  $text';
    } else {
      final st = rules.status(s, _lang);
      text = '${okt(_lang, 'turnOf', _okName(s.turn))}${st.isEmpty ? '' : '  ·  $st'}';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.42), borderRadius: BorderRadius.circular(14)),
      child: Text(text,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
    );
  }

  /// Ahşap kenarlı çuha yüzey.
  Widget _ttSurface(_TileTheme th, Widget child) => Container(
        margin: const EdgeInsets.fromLTRB(6, 2, 6, 4),
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: th.rim),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 6))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(center: const Alignment(0, -0.1), radius: 1.05, colors: th.felt, stops: const [0, 0.62, 1]),
            ),
            child: CustomPaint(
              painter: _FeltMotif(th),
              child: Padding(
                padding: const EdgeInsets.all(6),
                // Masa düzeni fiziksel: sağdan sola dillerde de "sol" oyuncu solda.
                child: Directionality(textDirection: TextDirection.ltr, child: child),
              ),
            ),
          ),
        ),
      );

  /// Kart dışı hamle düğmeleri, ipucu ve geri al.
  Widget _ttActions(List<TAction> legal) {
    final buttons = legal
        .where((a) => !rules.isCardPlay(a) && !(rules.tileStyle == kTileDomino && a.kind == 0))
        .take(10)
        .toList();
    return SizedBox(
      height: 50,
      child: Row(children: [
        Expanded(
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            children: [
              for (final a in buttons)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Center(
                    child: StudioChoice(
                      hinted: _hint == a,
                      selected: a.kind == 9,
                      onPressed: () => _human(a),
                      label: rules.actionLabel(a, _lang),
                    ),
                  ),
                ),
            ],
          ),
        ),
        StudioRoundAction(
            onPressed: _ended || _busy || !_isLocal(s.turn) || _cover || s.over ? null : _useHint, icon: Icons.lightbulb, tooltip: ctx.t('hint')),
        StudioRoundAction(onPressed: _undo.isNotEmpty && !_busy && !_ended && !s.over ? _doUndo : null, icon: Icons.undo, tooltip: ctx.t('undo')),
        const SizedBox(width: 4),
      ]),
    );
  }

  /// Oyuncunun eli: tek sıra, büyük taşlar; oynanabilenler yukarıda.
  Widget _ttHand(double w, double tw, List<TAction> legal, {KCard? drawn}) {
    final cards = [...s.hands[me]];
    if (drawn != null && cards.remove(drawn)) cards.add(drawn);
    final playable = {for (final a in legal) if (rules.isCardPlay(a) || (rules.tileStyle == kTileDomino && a.kind == 0)) ...a.cards};
    final th = tw * rules.tileAspect;
    return SizedBox(
      height: th + 14,
      child: Row(textDirection: TextDirection.ltr, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final c in cards)
          Padding(
            padding: EdgeInsets.only(left: c == drawn ? tw * 0.4 : 1, right: 1),
            child: GestureDetector(
              onTap: () => _tapCard(c),
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 140),
                padding: EdgeInsets.only(bottom: _selected.contains(c) ? 12 : (playable.contains(c) ? 6 : 0)),
                child: _tt(c, tw,
                    hl: _selected.contains(c) || (_hint != null && _hint!.cards.contains(c)),
                    dim: legal.isNotEmpty && playable.isNotEmpty && !playable.contains(c)),
              ),
            ),
          ),
      ]),
    );
  }

  // ---- Mahjong ------------------------------------------------------------------

  Widget _mjRiver(int seat, double mw, int perRow) {
    final mj = rules as MahjongRules;
    final i = mj.riverBase + seat;
    final river = i < s.piles.length ? s.piles[i] : const <KCard>[];
    final last = s.piles[1].isNotEmpty ? s.piles[1].last : -1;
    return SizedBox(
      width: perRow * (mw + 1),
      child: Wrap(spacing: 1, runSpacing: 1, children: [
        for (final t in river) _tt(t, mw, hl: t == last && s.lastSeat == seat),
      ]),
    );
  }

  Widget _mjExposed(int seat, double mw) {
    final mj = rules as MahjongRules;
    final ex = s.piles[mj.exposedBase + seat];
    if (ex.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 1, runSpacing: 2, alignment: WrapAlignment.center, children: [for (final t in ex) _tt(t, mw)]);
  }

  Widget _mjCentre(double mw) {
    final mj = rules as MahjongRules;
    const winds = ['東', '南', '西', '北'];
    final wall = s.piles[0].length - (mj.riichiLike ? 14 : 0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(winds[mj.roundWind.clamp(0, 3)],
            style: const TextStyle(color: _gold, fontSize: 22, fontWeight: FontWeight.w900, fontFamilyFallback: ['Noto Sans CJK', 'Noto Sans CJK JP'])),
        const SizedBox(width: 8),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            _tt(2000, 12, up: false),
            const SizedBox(width: 4),
            Text('${math.max(0, wall)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
          ]),
          Text(winds[mj.seatWind(s, me)],
              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w800, fontFamilyFallback: ['Noto Sans CJK', 'Noto Sans CJK JP'])),
        ]),
        if (mj.riichiLike) ...[
          const SizedBox(width: 8),
          Column(mainAxisSize: MainAxisSize.min, children: [
            _tt(2000 + s.vars[3] * 4, mw.clamp(16.0, 26.0)),
            const Text('DORA', style: TextStyle(color: _gold, fontSize: 9.5, fontWeight: FontWeight.w900)),
          ]),
        ],
      ]),
    );
  }

  Widget _mjBuild(BuildContext context) {
    final legal = _isLocal(s.turn) && s.turn == me && !s.over && !_busy && !_cover && !_summary ? rules.legalActions(s) : const <TAction>[];
    final th = _seatThemeFor(rules);
    return LayoutBuilder(builder: (context, cons) {
      final w = cons.maxWidth, h = cons.maxHeight;
      final wide = w > h;
      final n = s.seats;
      final ts = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
      final handN = math.max(14, s.hands[me].length + 1);
      final tw = math.min((wide ? w * 0.75 : w - 16) / handN - 2, h * 0.075 / ts).clamp(18.0, 52.0);
      final mw = (wide ? 22.0 : (w - 40) / 16).clamp(13.0, 26.0);
      int seatAt(int k) => (me + k) % n;
      final top = n == 4 ? seatAt(2) : -1;
      final left = n == 4 ? seatAt(3) : (n == 3 ? seatAt(2) : -1);
      final right = seatAt(1);
      final sideW = wide ? 150.0 : 86.0;
      Widget side(int seat) => SizedBox(
            width: sideW,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _ttSeat(seat, maxW: sideW),
                const SizedBox(height: 4),
                _mjExposed(seat, mw * 0.8),
                const SizedBox(height: 4),
                _mjRiver(seat, mw * 0.85, wide ? 6 : 4),
              ]),
            ),
          );
      final drawn = s.vars[6] > 0 && s.turn == me ? s.vars[6] - 1 : null;
      return Stack(children: [
        Column(children: [
          _okTopBar(),
          Expanded(
            child: _ttSurface(
              th,
              Column(children: [
                if (top >= 0)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Align(alignment: Alignment.topLeft, child: _mjExposed(top, mw * 0.8))),
                    FittedBox(fit: BoxFit.scaleDown, child: _ttSeat(top, maxW: wide ? 150 : 120)),
                    Expanded(child: Align(alignment: Alignment.topRight, child: _mjRiver(top, mw * 0.85, wide ? 10 : 6))),
                  ]),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (left >= 0) side(left),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: _mjCentre(mw))),
                        const SizedBox(height: 8),
                        Flexible(child: SingleChildScrollView(child: _mjRiver(me, mw, wide ? 12 : 7))),
                      ]),
                    ),
                    side(right),
                  ]),
                ),
                const SizedBox(height: 4),
                _mjExposed(me, mw),
                const SizedBox(height: 4),
                _ttStatus(),
              ]),
            ),
          ),
          _ttActions(legal),
          if (_cover)
            _CoverCard(
              text: ctx.t('pass_device', {'p': ctx.seatName(_shown)}),
              sub: ctx.t('tap_when_ready'),
              height: tw * rules.tileAspect + 14,
              onTap: () => _set(() => _cover = false),
            )
          else
            _ttHand(w, tw, legal, drawn: drawn),
          const SizedBox(height: 6),
        ]),
      ]);
    });
  }

  // ---- Domino -------------------------------------------------------------------

  /// Taş sırasının yılan dizilimi: satırlar soldan sağa, sonra sağdan sola.
  Widget _dmLine(double w, double h, List<TAction> legal) {
    final line = s.piles[1];
    if (line.isEmpty) {
      return Center(
        child: Container(
          width: 60,
          height: 34,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white38, width: 1.4),
          ),
        ),
      );
    }
    // Taş boyu: hepsi tek sıraya sığmazsa satırlara bölünür.
    final u0 = (math.sqrt((w * h) / (line.length * 2.6 + 4))).clamp(12.0, 30.0);
    final u = u0;
    final rowsMax = math.max(1, (h / (u * 2.3)).floor());
    final perRowW = w - u;
    final placed = <(KCard, Offset, bool, bool)>[]; // taş, konum, çift mi, ters mi
    var x = 0.0, row = 0;
    var dir = 1;
    final rowW = <int, double>{};
    for (final t in line) {
      final dbl = dominoA(t) == dominoB(t);
      final tw = dbl ? u : u * 2;
      if (x + tw > perRowW && row < rowsMax - 1) {
        row++;
        dir = -dir;
        x = 0;
      }
      placed.add((t, Offset(x, row * u * 2.3), dbl, dir < 0));
      x += tw + 2;
      rowW[row] = x;
    }
    final rows = row + 1;
    final totalH = rows * u * 2.3;
    final maxW = rowW.values.fold<double>(0, math.max);
    final sel = _selected.length == 1 ? _selected.first : null;
    final ends = sel == null ? const <TAction>[] : legal.where((a) => a.kind == 0 && a.cards.first == sel).toList();
    final children = <Widget>[];
    for (var i = 0; i < placed.length; i++) {
      final (t, o, dbl, rev) = placed[i];
      final rw = rowW[(o.dy / (u * 2.3)).round()] ?? maxW;
      final left = rev ? (rw - 2) - o.dx - (dbl ? u : u * 2) : o.dx;
      final shift = (maxW - rw) / 2;
      children.add(Positioned(
        left: left + shift,
        top: o.dy + (dbl ? 0 : u * 0.5),
        child: SizedBox(
          width: dbl ? u : u * 2,
          height: dbl ? u * 2 : u,
          child: CustomPaint(
              painter: _TileP(t, kTileDomino, true, _style,
                  hl: i == 0 || i == placed.length - 1 ? ends.isNotEmpty : false, turns: dbl ? 0 : (rev ? 1 : -1))),
        ),
      ));
    }
    Widget endMark(TAction a) {
      final first = a.target == 0;
      final (_, o, dbl, rev) = placed[first ? 0 : placed.length - 1];
      final rw = rowW[(o.dy / (u * 2.3)).round()] ?? maxW;
      final tw = dbl ? u : u * 2;
      final lx = rev ? (rw - 2) - o.dx - tw : o.dx;
      // Uç işareti taşın dışa bakan yanında.
      final outward = first ? (rev ? 1 : -1) : (rev ? -1 : 1);
      final ex = outward < 0 ? lx - u * 1.3 : lx + tw + u * 0.3;
      return Positioned(
        left: ex + (maxW - rw) / 2,
        top: o.dy + u * 0.4,
        child: GestureDetector(
          onTap: () => _human(a),
          child: Container(
            width: u * 1.1,
            height: u * 1.2,
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(6),
              boxShadow: [BoxShadow(color: _gold.withValues(alpha: 0.6), blurRadius: 10)],
            ),
            child: Icon(outward < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: const Color(0xFF3A2600), size: u),
          ),
        ),
      );
    }

    if (ends.length > 1) {
      for (final a in ends) {
        children.add(endMark(a));
      }
    }
    return Center(
      child: SizedBox(
        width: maxW + u * 3,
        height: totalH,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: u * 1.5, top: 0, right: 0, bottom: 0, child: Stack(clipBehavior: Clip.none, children: children)),
        ]),
      ),
    );
  }

  Widget _dmBuild(BuildContext context) {
    final legal = _isLocal(s.turn) && s.turn == me && !s.over && !_busy && !_cover && !_summary ? rules.legalActions(s) : const <TAction>[];
    final th = _seatThemeFor(rules);
    return LayoutBuilder(builder: (context, cons) {
      final w = cons.maxWidth, h = cons.maxHeight;
      final wide = w > h;
      final n = s.seats;
      final ts = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
      final hn = math.max(7, s.hands[me].length);
      final tw = math.min((wide ? w * 0.6 : w - 16) / hn - 4, h * 0.1 / ts).clamp(20.0, 46.0);
      int seatAt(int k) => (me + k) % n;
      final top = n == 2 ? seatAt(1) : (n == 4 ? seatAt(2) : -1);
      final left = n == 4 ? seatAt(3) : (n == 3 ? seatAt(2) : -1);
      final right = n >= 3 ? seatAt(1) : -1;
      final sideW = wide ? 120.0 : 78.0;
      final yard = s.piles[0].length;
      final pts = rules.finalScores(s);
      String? extra(int seat) => pts[seat] != 0 ? '★${pts[seat]}' : null;
      return Column(children: [
        _okTopBar(),
        Expanded(
          child: _ttSurface(
            th,
            Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 70,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Stack(clipBehavior: Clip.none, children: [
                      for (var k = math.min(3, yard) - 1; k >= 0; k--)
                        Transform.translate(offset: Offset(k * 2.0, -k * 2.0), child: _tt(1000, 20, up: false)),
                    ]),
                    const SizedBox(height: 4),
                    Text('$yard', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                  ]),
                ),
                Expanded(child: Center(child: top >= 0 ? _ttSeat(top, maxW: wide ? 150 : 130, extra: extra(top)) : const SizedBox(height: 40))),
                const SizedBox(width: 70),
              ]),
              Expanded(
                child: Row(children: [
                  if (left >= 0) SizedBox(width: sideW, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _ttSeat(left, maxW: sideW, extra: extra(left))))),
                  Expanded(child: LayoutBuilder(builder: (c, lc) => _dmLine(lc.maxWidth, lc.maxHeight, legal))),
                  if (right >= 0) SizedBox(width: sideW, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _ttSeat(right, maxW: sideW, extra: extra(right))))),
                ]),
              ),
              _ttStatus(),
            ]),
          ),
        ),
        _ttActions(legal),
        if (_cover)
          _CoverCard(
            text: ctx.t('pass_device', {'p': ctx.seatName(_shown)}),
            sub: ctx.t('tap_when_ready'),
            height: tw * rules.tileAspect + 14,
            onTap: () => _set(() => _cover = false),
          )
        else
          _ttHand(w, tw, legal),
        const SizedBox(height: 6),
      ]);
    });
  }

  Widget _seatFrame(Widget child) {
    final look = StudioLook.of(context);
    final th = _seatThemeFor(rules);
    return StudioChrome(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: look.accent.withValues(alpha: 0.55), width: 1.4),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: th.room)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
