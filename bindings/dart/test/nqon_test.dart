// SPDX-License-Identifier: Apache-2.0
import 'dart:io';
import '../lib/nqon.dart';

void main() {
  final file = File.fromUri(Platform.script.resolve('../../../examples/project-latest.nqon'));
  final doc = NqonParser.parse(file.readAsStringSync());
  if (doc['name'] != 'demo' || doc['version'] != '>' || doc['private'] != true) {
    throw StateError('Dart mismatch');
  }
  if ((doc['packages'] as Map)['forge'] != '>') throw StateError('Dart forge mismatch');
  print('DART_BINDINGS_OK');
}
