import 'package:langlottie/langlottie.dart';
import 'package:test/test.dart';

void main() {
  test('when emitting the key parameter, it should forward the key and omit a duplicate field', () {
    const key = WidgetParameter(name: 'key', type: 'Key?');

    expect((key.signature, key.constructorInitializer, key.fieldDeclaration), ('Key? key', 'super.key', null));
  });

  test('when an optional parameter has no default, it should omit the initializer value', () {
    const width = WidgetParameter(name: 'width', type: 'double?');

    expect(
      (width.signature, width.constructorInitializer, width.fieldDeclaration),
      ('double? width', 'this.width', '  final double? width;\n'),
    );
  });

  test('when a parameter has a default, it should keep accessor and constructor defaults in sync', () {
    const clip = WidgetParameter(name: 'clip', type: 'bool', defaultValue: 'true');

    expect((clip.signature, clip.constructorInitializer), ('bool clip = true', 'this.clip = true'));
  });

  test('when a parameter is required, it should preserve the requirement and document the field', () {
    const title = WidgetParameter(name: 'title', type: 'String', required: true, documentation: 'Title to display.');

    expect(
      (title.signature, title.constructorInitializer, title.fieldDeclaration),
      ('required String title', 'required this.title', '  /// Title to display.\n  final String title;\n'),
    );
  });
}
