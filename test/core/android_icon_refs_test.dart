import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Une icône Android citée par nom dans Dart mais absente bloque le démarrage.
void main() {
  test('les icônes mipmap citées dans lib/ existent', () {
    final refs = RegExp(r"'@mipmap/(\w+)'|name: '(\w+)',\s*defType: 'mipmap'");
    final noms = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final m in refs.allMatches(f.readAsStringSync()))
            m.group(1) ?? m.group(2)!,
    ];
    expect(noms, isNotEmpty);
    for (final nom in noms) {
      expect(
        File('android/app/src/main/res/mipmap-hdpi/$nom.png').existsSync(),
        isTrue,
        reason: '@mipmap/$nom introuvable',
      );
    }
  });
}
