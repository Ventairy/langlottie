import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

/// Loads the compiler for the Dart process running the generator.
abstract final class CompilerLibrary {
  static const Map<Abi, String> binaries = {
    Abi.linuxArm: 'linux_arm.so',
    Abi.linuxArm64: 'linux_arm64.so',
    Abi.linuxRiscv64: 'linux_riscv64.so',
    Abi.linuxX64: 'linux_x64.so',
    Abi.macosArm64: 'macos_arm64.dylib',
    Abi.macosX64: 'macos_x64.dylib',
    Abi.windowsArm64: 'windows_arm64.dll',
    Abi.windowsX64: 'windows_x64.dll',
  };

  static DynamicLibrary load() {
    final host = Abi.current();
    final name = binaries[host];
    if (name == null) throw UnsupportedError('Langlottie does not support the $host build host.');

    final library = File.fromUri(_packageRoot().resolve('native/$name'));
    if (!library.existsSync()) {
      throw StateError('Missing Langlottie compiler for $host at ${library.path}. Reinstall the package.');
    }
    return DynamicLibrary.open(library.path);
  }

  static Uri _packageRoot() {
    // Flutter's test runner does not expose the isolate package map.
    const flutter = bool.fromEnvironment('dart.library.ui');
    if (!flutter) {
      final uri = Isolate.resolvePackageUriSync(Uri.parse('package:langlottie/src/core.dart'));
      if (uri != null) return uri.resolve('../../');
    }

    // AOT builders run from a snapshot. In a pub workspace the package
    // configuration can be several directories above the entrypoint.
    var directory = flutter ? Directory.current : File.fromUri(Platform.script).parent;
    while (true) {
      final package = _fromConfig(directory.uri.resolve('.dart_tool/package_config.json'));
      if (package != null) return package;
      if (directory.parent.path == directory.path) break;
      directory = directory.parent;
    }
    throw StateError('Could not locate langlottie in the build host package configuration.');
  }

  static Uri? _fromConfig(Uri uri) {
    final config = File.fromUri(uri);
    if (!config.existsSync()) return null;
    final document = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
    for (final package in document['packages']! as List<Object?>) {
      if (package case {'name': 'langlottie', 'rootUri': final String root}) {
        final resolved = uri.resolve(root);
        return resolved.path.endsWith('/') ? resolved : resolved.replace(path: '${resolved.path}/');
      }
    }
    return null;
  }
}
