import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Se o aparelho tem voz para falar português.
enum VoiceSupport {
  /// Tem voz em português do Brasil.
  brazilian,

  /// Não tem a do Brasil, mas tem outra em português (de Portugal): o app
  /// fala com ela.
  otherPortuguese,

  /// Não tem voz em português instalada: quem ainda não lê fica sem as
  /// instruções. A Área dos pais avisa e explica como instalar.
  missing,

  /// O aparelho não respondeu; o app tenta falar em pt-BR mesmo assim.
  unknown,
}

extension VoiceSupportWarning on VoiceSupport {
  /// Vale avisar os pais (falta a voz do Brasil)?
  bool get needsAttention =>
      this == VoiceSupport.missing || this == VoiceSupport.otherPortuguese;
}

/// Narração por voz.
///
/// Crianças de 3 a 6 anos ainda não leem: falar o nome do jogo, da
/// dificuldade e de cada carta é o que torna o app navegável sem texto.
abstract class Narrator {
  /// Fala [text], interrompendo qualquer fala anterior.
  Future<void> speak(String text);

  Future<void> stop();

  /// Confere se o aparelho tem voz em português.
  Future<VoiceSupport> checkVoice();
}

/// Narrador real, com o text-to-speech do aparelho em pt-BR (ou, na falta
/// dele, em pt-PT).
class TtsNarrator implements Narrator {
  TtsNarrator() : _tts = FlutterTts();

  final FlutterTts _tts;
  Future<void>? _setup;
  Future<VoiceSupport>? _support;

  Future<void> _configure() async {
    final support = await checkVoice();
    final language = support == VoiceSupport.otherPortuguese
        ? 'pt-PT'
        : 'pt-BR';
    await _tts.setLanguage(language);
    await _tts.setSpeechRate(0.45);
    await _tts.setPitch(1.1);
  }

  @override
  Future<VoiceSupport> checkVoice() => _support ??= _detectVoice();

  Future<VoiceSupport> _detectVoice() async {
    try {
      if (await _hasVoice('pt-BR')) return VoiceSupport.brazilian;
      if (await _hasVoice('pt-PT')) return VoiceSupport.otherPortuguese;
      return VoiceSupport.missing;
    } catch (error) {
      debugPrint('Narrator: não deu para conferir a voz: $error');
      return VoiceSupport.unknown;
    }
  }

  /// No Android, a voz precisa estar baixada: o app não usa internet, então
  /// uma voz que depende de rede não fala. Nos outros, basta a língua existir.
  Future<bool> _hasVoice(String language) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _tts.isLanguageInstalled(language) == true;
    }
    return await _tts.isLanguageAvailable(language) == true;
  }

  @override
  Future<void> speak(String text) async {
    try {
      await (_setup ??= _configure());
      await _tts.stop();
      await _tts.speak(text);
    } catch (error) {
      // Sem motor de voz no aparelho o jogo continua funcionando, só sem som.
      debugPrint('Narrator: falha ao falar "$text": $error');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
