import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'compiler_library.dart';
import 'parsers/invalid_lottie_exception.dart';
import 'parsers/unsupported_lottie_feature.dart';

/// The build host owns one native compiler instance per isolate.
final class NativeCompiler {
  NativeCompiler._(DynamicLibrary library)
    : _allocate = library.lookupFunction<Pointer<Uint8> Function(Uint32), Pointer<Uint8> Function(int)>('ll_alloc'),
      _free = library.lookupFunction<Void Function(Pointer<Uint8>, Uint32), void Function(Pointer<Uint8>, int)>(
        'll_free',
      ),
      _compile = library
          .lookupFunction<
            Pointer<Uint8> Function(Pointer<Uint8>, Uint32),
            Pointer<Uint8> Function(Pointer<Uint8>, int)
          >('ll_compile');

  static final instance = NativeCompiler._(CompilerLibrary.load());

  // Four little-endian length bytes and one status byte. See core/src/abi.rs.
  static const _headerLength = 5;

  final Pointer<Uint8> Function(int) _allocate;
  final void Function(Pointer<Uint8>, int) _free;
  final Pointer<Uint8> Function(Pointer<Uint8>, int) _compile;

  String compile(String source) {
    final bytes = utf8.encode(source);
    final input = _allocate(bytes.length);
    try {
      input.asTypedList(bytes.length).setAll(0, bytes);
      return _readResult(_compile(input, bytes.length));
    } finally {
      _free(input, bytes.length);
    }
  }

  String _readResult(Pointer<Uint8> result) {
    final header = ByteData.sublistView(result.asTypedList(_headerLength));
    final size = header.getUint32(0, Endian.little);
    try {
      final text = utf8.decode((result + _headerLength).asTypedList(size));
      return switch (header.getUint8(4)) {
        0 => text,
        1 => throw InvalidLottieException(text),
        2 => throw UnsupportedLottieFeature(text),
        final status => throw StateError('Unknown Langlottie status $status.'),
      };
    } finally {
      _free(result, _headerLength + size);
    }
  }
}
