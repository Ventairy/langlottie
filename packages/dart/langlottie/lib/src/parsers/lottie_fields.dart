part of 'lottie_parser.dart';

typedef _Json = Map<String, Object?>;

/// Typed access to the object and array fields in the compiler's JSON model.
extension _LottieFields on _Json {
  num number(String key) => this[key]! as num;

  _Json? object(String key) => this[key] as _Json?;

  List<_Json> objects(String key) => (this[key] as List<Object?>?)?.cast<_Json>() ?? const [];
}
