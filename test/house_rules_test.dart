// Ev kuralları (oyun içi ayar ekranı): seçimler bölüm tanımından motora geçer.
import 'package:flutter_test/flutter_test.dart';
import 'package:kart_motoru/kart_motoru.dart';
import 'package:studio_core/core/level_plan.dart';
import 'package:studio_core/experience/house_rules.dart';

void main() {
  test('Konken: 4 joker, 14 kart, 51 açılış elde uygulanır ve oyun biter', () {
    final rules = TableGameRules(gameId: 'oyun-konken', aiScale: 0.5, rulesFor: (_) => const KonkenRules());
    final planner = LevelPlanner(gameId: rules.gameId, optionalMechanics: const []);
    final opts = HouseRules.forGame('oyun-konken');
    final mech = HouseRules.toMechanics({'openMin': 51, 'jokers': 4, 'handSize': 14}, opts);
    final base = planner.spec(3);
    final spec = base.copyWith(mechanics: [...base.mechanics, ...mech]);
    final gl = rules.build(spec);
    expect(gl.validation.ok, isTrue);
    final r = gl.puzzle.rules as KonkenRules;
    expect(r.openMin, 51);
    expect(r.jokers, 4);
    expect(r.handSize, 14);
    expect(gl.puzzle.start.hands.first.length, inInclusiveRange(14, 15));
    final jokers = r.deck().where(isJokerCard).length;
    expect(jokers, 4);
    expect(TableGameRules.simulate(gl.puzzle).over, isTrue);
    // Ev kuralı yoksa varsayılan.
    final plain = rules.build(base).puzzle.rules as KonkenRules;
    expect(plain.handSize, 10);
    expect(plain.jokers, 2);
  });
}
