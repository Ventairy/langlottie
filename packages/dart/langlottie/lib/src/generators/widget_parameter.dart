/// Describes a single constructor parameter on a generated widget.
class WidgetParameter {
  /// Describes a named parameter shared by a widget and its generated accessor.
  const WidgetParameter({
    required this.name,
    required this.type,
    this.defaultValue,
    this.required = false,
    this.documentation,
  });

  /// Parameter name as it appears in the constructor (e.g. `width`, `color1`).
  final String name;

  /// Dart type expression (e.g. `double?`, `Color?`, `bool`).
  final String type;

  /// Default value expression as a Dart literal (e.g. `true`) or null.
  final String? defaultValue;

  /// When true, the parameter must be named and required
  /// (emitted as `required this.xxx`).
  final bool required;

  /// Consumer-facing description emitted on generated widget fields.
  final String? documentation;

  /// Emits this parameter in a named function or constructor signature.
  String get signature => _parameter('$type $name');

  /// Emits the constructor initializer for an instance field.
  String get constructorInitializer => name == 'key' ? 'super.key' : _parameter('this.$name');

  /// Emits this parameter as a generated widget field, or null for `key`.
  String? get fieldDeclaration {
    if (name == 'key') return null;
    final comment = documentation == null ? '' : '  /// $documentation\n';
    return '$comment  final $type $name;\n';
  }

  String _parameter(String declaration) {
    if (required) return 'required $declaration';
    if (defaultValue != null) return '$declaration = $defaultValue';
    return declaration;
  }
}
