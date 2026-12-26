import 'package:langlottie/src/models/lottie_animated_scalar.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:test/test.dart';

void main() {
  test('when flattening a nested group, it should preserve paint order and inherit only missing paint', () {
    const before = LottieRect(positionX: 1, positionY: 0, width: 1, height: 1, cornerRadius: 0);
    const inside = LottieRect(positionX: 2, positionY: 0, width: 1, height: 1, cornerRadius: 0);
    const after = LottieRect(positionX: 3, positionY: 0, width: 1, height: 1, cornerRadius: 0);
    const red = LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100);
    const blue = LottieFill(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100);
    const nested = LottieGroup(name: 'nested', items: [inside, blue]);
    const group = LottieGroup(name: 'root', items: [before, nested, after, red]);
    expect(group.flatten().map((batch) => batch.items), [
      [before, red],
      [inside, blue],
      [after, red],
    ]);
  });

  test('when a child also translates, it should not use the shared rotation path', () {
    const path = LottiePath(vertices: [], inTangents: [], outTangents: [], closed: true);
    const motion = LottieAnimatedScalar(animated: true);
    const transform = LottieGroupTransform(animatedRotation: motion, animatedPositionX: motion);
    const child = LottieGroup(name: 'rotating', items: [path, transform]);
    const red = LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100);
    const group = LottieGroup(name: 'root', items: [path, child, red]);
    expect(group.rotatingChildWithSharedFill, isNull);
  });

  group('LottieGroup', () {
    test('when creating a group with items, it should store name and items', () {
      const rect = LottieRect(positionX: 0, positionY: 0, width: 10, height: 10, cornerRadius: 0);
      const group = LottieGroup(name: 'My Group', items: [rect]);

      expect((group.name, group.items.length), ('My Group', 1));
    });

    test('when creating a group with no items, it should store an empty list', () {
      const group = LottieGroup(name: 'Empty', items: []);

      expect(group.items, isEmpty);
    });

    test('when a group has fill and stroke as items, it should store them as shapes', () {
      const fill = LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100);
      const stroke = LottieStroke(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 100, width: 2);
      const group = LottieGroup(name: 'Colored', items: [fill, stroke]);

      expect(group.items.length, 2);
    });
  });
}
