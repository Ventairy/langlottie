import 'dart:io';

import 'package:langlottie/src/models/lottie_animation.dart';
import 'package:langlottie/src/models/lottie_layer.dart';
import 'package:langlottie/src/models/lottie_shape.dart';
import 'package:langlottie/src/parsers/lottie_parser.dart';
import 'package:test/test.dart';

import '../generator_fixture.dart';

void main() {
  for (final (asset, expectations) in [
    (
      'path_morph',
      [
        contains('Path __path0_0_0(double frame)'),
        contains('canvas.drawPath(__path0_0_0(frame)'),
        isNot(contains('__path0_0_0Revision')),
        isNot(contains('const Cubic(')),
      ],
    ),
    (
      'path_morph_constant',
      [
        contains('static final Path __path0_0_0 = Path()'),
        isNot(contains('__path0_0_0Frame')),
        isNot(contains('_transformCurve')),
      ],
    ),
    ('path_morph_hold', [contains('_transformCurve0(progress)'), contains('const Cubic(0.42, 0, 1, 1)')]),
    (
      'path_morph_compound',
      [
        contains('_compoundFillPath0_0Revision0 == __path0_0_0Revision'),
        contains('Path _compoundFillPath0_0(double frame)'),
        contains('static final RRect _compoundFillPath0_0RRect1'),
        contains('..addPath(__path0_0_0Value, Offset.zero)'),
        contains('..fillType = PathFillType.evenOdd'),
      ],
    ),
    (
      'path_morph_hierarchy',
      [
        contains('Path _treePaintPath0_1_2(double frame)'),
        contains('static final Float64List _treePaintPath'),
        contains('matrix4: _treePaintPath'),
        contains('__treePath0_2_0(frame)'),
        contains('Path _treePaintPath0_1_3(double frame) => _treePaintPath0_1_2(frame);'),
        contains('__treePath0_2_0Value, Offset.zero'),
      ],
    ),
    ('path_morph_precomp', [contains('(frame - -30) / 2'), contains('Path __path2_0_0(double frame)')]),
  ]) {
    test('when generating $asset, it should update geometry through its supported paint and timing path', () {
      final animation = LottieParser.parse(
        File('test/fixtures/consumer/$asset.json').readAsStringSync(),
      );
      final output = GeneratorFixture.build(animation, 'assets/lotties/$asset.json').generateWidgetClass();
      expect(output, allOf(expectations));
    });
  }

  test('when generating code for an open path, it should not close the generated path', () {
    const openPathAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Open Path',
      layers: [
        LottieLayer(
          name: 'Path Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Open Path Group',
              items: [
                LottiePath(
                  vertices: [
                    [0, 0],
                    [10, 10],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottieStroke(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(openPathAnimation, 'assets/lottie/open_path.json');
    final code = generator.generateWidgetClass();

    expect(code, isNot(contains('..close()')));
  });

  test('when generating code with a static path, it should compile path commands without retaining point lists', () {
    const staticPathAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Static Path',
      layers: [
        LottieLayer(
          name: 'Path Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottiePath(
                  vertices: [
                    [0, 0],
                    [10, 10],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottieStroke(colorR: 0, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(staticPathAnimation, 'assets/lottie/static_path.json');
    final code = generator.generateWidgetClass();

    expect(
      code,
      allOf(
        contains('static final Path __path0_0_0 = Path()'),
        contains('..moveTo(0, 0)'),
        contains('..cubicTo(0, 0, 10, 10, 10, 10)'),
        isNot(contains('_path0_0_0Vertices')),
        isNot(contains('static Path? _cached_path0_0_0')),
      ),
    );
  });

  test('when compiling path control points, it should preserve the previous component rounding order', () {
    const roundedPathAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Rounded Path',
      layers: [
        LottieLayer(
          name: 'Path Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottiePath(
                  vertices: [
                    [0.00006, 0],
                    [1, 1],
                  ],
                  inTangents: [
                    [0, 0],
                    [0, 0],
                  ],
                  outTangents: [
                    [0.00006, 0],
                    [0, 0],
                  ],
                  closed: false,
                ),
                LottieStroke(colorR: 0, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(roundedPathAnimation, 'assets/lottie/rounded_path.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('..cubicTo(0.0002, 0, 1, 1, 1, 1)'));
  });

  test('when generating code with a closed path, it should include close()', () {
    const closedPathAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Closed Path',
      layers: [
        LottieLayer(
          name: 'Path Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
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
                LottieStroke(colorR: 0, colorG: 0, colorB: 0, colorA: 1, opacity: 100, width: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(closedPathAnimation, 'assets/lottie/closed_path.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('..close()'));
  });

  test('when generating code with an even-odd fill path, it should include PathFillType.evenOdd', () {
    const evenOddAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'EvenOdd Path',
      layers: [
        LottieLayer(
          name: 'Path Layer',
          shapeGroups: [
            LottieGroup(
              name: 'Group',
              items: [
                LottiePath(
                  vertices: [
                    [0, 0],
                    [50, 0],
                    [50, 50],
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
                LottieFill(colorR: 0, colorG: 1, colorB: 0, colorA: 1, opacity: 100, fillRule: 2),
              ],
            ),
          ],
        ),
      ],
    );
    final generator = GeneratorFixture.build(evenOddAnimation, 'assets/lottie/even_odd.json');
    final code = generator.generateWidgetClass();

    expect(code, contains('PathFillType.evenOdd'));
  });

  test('when transformed hierarchy paths share geometry, it should compile one path object', () {
    const firstPath = LottiePath(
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
    );
    final secondPath = LottiePath(
      vertices: [
        for (final point in firstPath.vertices) [...point],
      ],
      inTangents: [
        for (final point in firstPath.inTangents) [...point],
      ],
      outTangents: [
        for (final point in firstPath.outTangents) [...point],
      ],
      closed: true,
    );
    final deduplicatedPathAnimation = LottieAnimation(
      width: 100,
      height: 100,
      frameRate: 60,
      inPoint: 0,
      outPoint: 60,
      name: 'Shared Paths',
      layers: [
        LottieLayer(
          name: 'Layer',
          shapeGroups: [],
          shapeTree: LottieGroup(
            name: 'Root',
            items: [
              const LottieGroup(
                name: 'First',
                items: [
                  firstPath,
                  LottieGroupTransform(positionX: 10),
                ],
              ),
              LottieGroup(
                name: 'Second',
                items: [
                  secondPath,
                  const LottieGroupTransform(positionX: 20),
                ],
              ),
              const LottieFill(colorR: 1, colorG: 0, colorB: 0, colorA: 1, opacity: 100),
            ],
          ),
        ),
      ],
    );
    final code = GeneratorFixture.build(
      deduplicatedPathAnimation,
      'assets/lottie/shared_paths.json',
    ).generateWidgetClass();

    expect(
      (
        identical(firstPath, secondPath),
        RegExp(r'static final Path __treePath\d+_\d+_\d+ = Path\(\)').allMatches(code).length,
        RegExp(r'static final Path __treePath\d+_\d+_\d+ = __treePath\d+_\d+_\d+;').allMatches(code).length,
        RegExp('matrix4:').allMatches(code).length,
      ),
      (false, 1, 1, 2),
    );
  });
}
