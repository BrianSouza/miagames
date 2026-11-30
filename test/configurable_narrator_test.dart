import 'package:flutter_test/flutter_test.dart';
import 'package:miagames/core/audio/configurable_narrator.dart';
import 'package:miagames/core/audio/narrator.dart';

import 'fake_narrator.dart';

void main() {
  test('só fala quando a voz está ligada', () async {
    final inner = FakeNarrator();
    var enabled = true;
    final narrator = ConfigurableNarrator(inner, isEnabled: () => enabled);

    await narrator.speak('Gato');
    enabled = false;
    await narrator.speak('Rato');

    expect(inner.spoken, ['Gato']);
  });

  test('confere a voz do aparelho mesmo com a narração desligada', () async {
    final inner = FakeNarrator()..voice = VoiceSupport.missing;
    final narrator = ConfigurableNarrator(inner, isEnabled: () => false);

    expect(await narrator.checkVoice(), VoiceSupport.missing);
  });

  test('avisa os pais quando falta a voz do Brasil', () {
    expect(VoiceSupport.brazilian.needsAttention, isFalse);
    expect(VoiceSupport.unknown.needsAttention, isFalse);
    expect(VoiceSupport.otherPortuguese.needsAttention, isTrue);
    expect(VoiceSupport.missing.needsAttention, isTrue);
  });
}
