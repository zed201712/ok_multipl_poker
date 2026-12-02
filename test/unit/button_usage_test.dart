import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files listed under "### 尚未套用" in docs/specs/design-system.md.
Set<String> _notYetApplied() {
  final lines = File('docs/specs/design-system.md').readAsLinesSync();
  final start = lines.indexOf('### 尚未套用');
  final files = <String>{};
  for (final line in lines.skip(start + 1)) {
    if (line.startsWith('#')) break;
    final match = RegExp(r'^- `(lib/[^`]+)`').firstMatch(line);
    if (match != null) files.add(match.group(1)!);
  }
  return files;
}

final _rawButton = RegExp(r'\b(ElevatedButton|TextButton|FilledButton|OutlinedButton)(\.icon)?\(');

void main() {
  test('spec 有尚未套用清單', () {
    expect(_notYetApplied(), isNotEmpty);
  });

  test('按鈕一律用 MyButton，除了 spec 列為尚未套用的檔案', () {
    final allowed = {'lib/style/my_button.dart', ..._notYetApplied()};
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || allowed.contains(path)) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].trimLeft().startsWith('//')) continue;
        if (_rawButton.hasMatch(lines[i])) offenders.add('$path:${i + 1}');
      }
    }
    expect(offenders, isEmpty);
  });

  test('尚未套用清單裡的檔案都還存在', () {
    for (final path in _notYetApplied()) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });
}
