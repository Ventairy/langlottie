import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  test('when a parsed Lottie has only ordinary top-level groups, it should retain primitive drawing fast paths', () {
    final parsed = LottieParser.parse(File('test/fixtures/lotties/pulse.json').readAsStringSync());
    final code = GeneratorFixture.build(parsed, 'assets/lotties/pulse.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final RRect _rrect0_0_0'),
        contains('canvas.drawRRect(_rrect0_0_0, fillPaint0_0);'),
        isNot(contains('_treePaintPath')),
      ),
    );
  });

  test('when one parent paint crosses a partially transparent child, it should retain the exact flat path', () {
    const shape = LottieRect(positionX: 20, positionY: 20, width: 20, height: 20, cornerRadius: 0);
    const transform = LottieGroupTransform(opacity: 50);
    const fill = LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100);
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Exact flat opacity',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(name: 'Child', items: [shape, transform, fill]),
          ],
          shapeTree: LottieGroup(
            name: 'Root',
            items: [
              LottieGroup(
                name: 'Parent',
                items: [
                  LottieGroup(name: 'Child', items: [shape, transform]),
                  fill,
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(animation, 'assets/lotties/exact_flat_opacity.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('canvas.drawRRect(_rrect0_0_0, fillPaint0_0);'),
        contains('layerOpacity * 0.5'),
        isNot(contains('_treePaintPath')),
      ),
    );
  });

  test('when a parent stroke crosses scaled nested geometry, it should keep the stroke width unscaled', () {
    const shape = LottieRect(positionX: 20, positionY: 20, width: 20, height: 20, cornerRadius: 0);
    const transform = LottieGroupTransform(scaleX: 200, scaleY: 200);
    const stroke = LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 4);
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Nested stroke scale',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(name: 'Child', items: [shape, transform, stroke]),
          ],
          shapeTree: LottieGroup(
            name: 'Root',
            items: [
              LottieGroup(
                name: 'Parent',
                items: [
                  LottieGroup(name: 'Child', items: [shape, transform]),
                  stroke,
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(animation, 'assets/lotties/nested_stroke_scale.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('_treePaintPath0_1_1'),
        contains('..strokeWidth = 4'),
        isNot(contains('canvas.scale(2, 2)')),
      ),
    );
  });

  test('when generating code with a fully transparent group, it should preserve later visible groups', () {
    const transparentGroupAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Transparent Group',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Hidden',
              ancestorTransforms: [LottieGroupTransform(opacity: 0)],
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 20, height: 20, cornerRadius: 0),
                LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
            LottieGroup(
              name: 'Visible',
              items: [
                LottieRect(positionX: 0, positionY: 0, width: 20, height: 20, cornerRadius: 0),
                LottieFill(colorR: 0, colorG: 1, colorB: 0, colorA: 1, opacity: 100),
                LottieGroupTransform(opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(transparentGroupAnimation, 'assets/lottie/transparent_group.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        isNot(contains('Group: Hidden')),
        isNot(contains('_rrect0_0_0')),
        isNot(contains('_strokePaint')),
        contains('Group: Visible'),
        contains('_rrect0_1_0'),
      ),
    );
  });

  test('when a hierarchy is fully transparent, it should omit its empty draw method and resources', () {
    const animation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Transparent hierarchy',
      layers: [
        LottieLayer(
          name: 'Hidden layer',
          shapeGroups: [],
          shapeTree: LottieGroup(
            name: 'Root',
            items: [
              LottieGroup(
                name: 'Hidden',
                items: [
                  LottieRect(positionX: 0, positionY: 0, width: 20, height: 20, cornerRadius: 0),
                  LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
                  LottieGroupTransform(opacity: 0),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(animation, 'assets/lottie/transparent_hierarchy.json').generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final Color? hiddenLayerColor;'),
        isNot(contains('_fillPaint')),
        isNot(contains('_treePaintPath')),
        isNot(contains('void _drawHiddenLayer0')),
      ),
    );
  });

  test('when flat paints have zero opacity, it should omit their layer and path data', () {
    const hiddenPaintAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Hidden Paints',
      layers: [
        LottieLayer(
          name: 'Hidden Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Hidden Group',
              items: [
                LottiePath(
                  vertices: [
                    [0, 0],
                    [10, 0],
                    [10, 10],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                    [0, 0],
                  ],
                  closed: true,
                ),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 0),
                LottieStroke(colorR: 0, colorG: 0, colorB: 1, colorA: 1, opacity: 0, width: 2),
              ],
            ),
          ],
          masks: [
            LottiePath(
              vertices: [
                [0, 0],
                [20, 0],
                [20, 20],
              ],
              inTangents: [
                [0, 0],
                [0, 0],
                [0, 0],
              ],
              outTangents: [
                [0, 0],
                [0, 0],
                [0, 0],
              ],
              closed: true,
            ),
          ],
        ),
      ],
    );
    final code = GeneratorFixture.build(hiddenPaintAnimation, 'assets/lottie/hidden_paints.json').generateWidgetClass();

    expect(
      code,
      allOf(
        isNot(contains('void _drawHiddenLayer0')),
        isNot(contains('static final Path __path0_0_0')),
        isNot(contains('static final Path __maskPath0_0')),
        isNot(contains('final Paint _fillPaint')),
        isNot(contains('final Paint _strokePaint')),
      ),
    );
  });

  test('when a visible paint has transparent default color, it should keep its override and draw', () {
    const transparentDefaultAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Transparent Default',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottieRect(positionX: 5, positionY: 5, width: 10, height: 10, cornerRadius: 0),
                LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 0, opacity: 100),
              ],
            ),
          ],
        ),
      ],
    );
    final code = GeneratorFixture.build(
      transparentDefaultAnimation,
      'assets/lottie/transparent_default.json',
    ).generateWidgetClass();

    expect(
      code,
      allOf(
        contains('final Color? layerColor;'),
        contains('canvas.drawRRect('),
        contains('overrides.layerColor ?? const Color(0x00ff0000)'),
      ),
    );
  });

  test('when a nested paint has zero opacity, it should omit only its hierarchy branch', () {
    const nestedPaintAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Nested Paints',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [],
          shapeTree: LottieGroup(
            name: 'Root',
            items: [
              LottieGroup(
                name: 'Hidden',
                items: [
                  LottiePath(
                    vertices: [
                      [0, 0],
                      [10, 0],
                      [10, 10],
                    ],
                    inTangents: [
                      [0, 0],
                      [0, 0],
                      [0, 0],
                    ],
                    outTangents: [
                      [0, 0],
                      [0, 0],
                      [0, 0],
                    ],
                    closed: true,
                  ),
                  LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 0),
                ],
              ),
              LottieGroup(
                name: 'Visible',
                items: [
                  LottiePath(
                    vertices: [
                      [20, 20],
                      [30, 20],
                      [30, 30],
                    ],
                    inTangents: [
                      [0, 0],
                      [0, 0],
                      [0, 0],
                    ],
                    outTangents: [
                      [0, 0],
                      [0, 0],
                      [0, 0],
                    ],
                    closed: true,
                  ),
                  LottieFill(colorR: 0, colorG: 1, colorB: 0, colorA: 1, opacity: 100),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(nestedPaintAnimation, 'assets/lottie/nested_paints.json').generateWidgetClass();

    expect(
      code,
      allOf([
        isNot(contains('static final Path __treePath0_1_0')),
        isNot(contains('// Group: Hidden')),
        contains('static final Path __treePath0_2_0'),
        contains('// Group: Visible'),
        contains('final Color? layerColor1;'),
        contains('final Color? layerColor2;'),
        contains('overrides.layerColor2 ?? const Color(0xff00ff00)'),
        predicate<String>((value) => RegExp(r'canvas\.drawPath\(_treePaintPath').allMatches(value).length == 1),
      ]),
    );
  });
}
