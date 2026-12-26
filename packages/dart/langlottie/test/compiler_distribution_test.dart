import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:langlottie/src/compiler_library.dart';
import 'package:test/test.dart';

void main() {
  test('the bundled compilers match the Rust sources, build scripts and supported hosts', () {
    final checksums = File('test/native.sha256').readAsLinesSync();
    final paths = [
      'core/Cargo.toml',
      'core/Cargo.lock',
      'tool/build_native.sh',
      'tool/zig_linker.sh',
      for (final file in Directory('core/src').listSync(recursive: true))
        if (file.path.endsWith('.rs')) file.uri.path,
      for (final name in CompilerLibrary.binaries.values) 'native/$name',
    ];

    expect(
      [for (final path in paths) '${sha256.convert(File(path).readAsBytesSync())}  $path'],
      unorderedEquals(checksums),
      reason: 'Run mise run build:dart to refresh the native compiler distribution.',
    );
  });

  test('a fresh process can generate a widget without any tools on PATH', () async {
    final project = Directory.systemTemp.createTempSync('langlottie consumer ');
    addTearDown(() => project.deleteSync(recursive: true));
    Directory.fromUri(project.uri.resolve('assets/')).createSync();
    Directory.fromUri(project.uri.resolve('lib/')).createSync();
    File('test/fixtures/lotties/pulse.json').copySync(project.uri.resolve('assets/coin_flip.json').toFilePath());

    final result = await Process.run(
      Platform.resolvedExecutable,
      [
        '--packages=${File('.dart_tool/package_config.json').absolute.path}',
        File('example/example.dart').absolute.path,
      ],
      environment: {'PATH': project.path},
      workingDirectory: project.path,
    );

    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final output = File.fromUri(project.uri.resolve('lib/coin_flip.g.dart'));
    expect(output.readAsStringSync(), contains('class CoinFlip extends StatefulWidget'));
  });
}
