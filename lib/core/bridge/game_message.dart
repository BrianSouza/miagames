import 'dart:convert';

/// Mensagens que um mini-jogo (WebView) envia ao Flutter pelo canal
/// `MiaGamesFlutter`. O JSON vem de dentro da WebView, então qualquer
/// mensagem malformada vira `null` em vez de derrubar a tela.
sealed class GameMessage {
  const GameMessage();

  static GameMessage? parse(String raw) {
    final Object? data;
    try {
      data = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (data is! Map<String, dynamic>) return null;

    return switch (data['type']) {
      'NAVIGATE_BACK' => const NavigateBack(),
      // Mensagem torta ainda é fatal: o jogo pediu ajuda, não dá para ignorar.
      'FATAL' => GameFatal(switch (data['message']) {
        final String text => text,
        _ => '',
      }),
      'SPEAK' => switch (data['text']) {
        final String text when text.trim().isNotEmpty => Speak(text),
        _ => null,
      },
      'GAME_COMPLETE' => GameComplete.fromJson(data),
      'SAVE_STATE' => SaveState.fromJson(data),
      _ => null,
    };
  }
}

/// O jogo pediu para voltar à Home.
class NavigateBack extends GameMessage {
  const NavigateBack();
}

/// O jogo avisou que não conseguiu continuar (script que não carregou,
/// exceção ou promessa rejeitada). A tela mostra a Mia e um jeito de voltar.
class GameFatal extends GameMessage {
  const GameFatal(this.message);

  /// Detalhe para o log. A criança não vê isso.
  final String message;
}

/// O jogo pediu para o Flutter falar um texto (a voz do navegador não
/// funciona na WebView do Android).
class Speak extends GameMessage {
  const Speak(this.text);
  final String text;
}

/// Partida concluída. Só os números que o Flutter salva; jogo e dificuldade
/// vêm da própria tela, não da mensagem.
class GameComplete extends GameMessage {
  const GameComplete({
    required this.stars,
    required this.moves,
    required this.timeSeconds,
  });

  final int stars;
  final int moves;
  final int timeSeconds;

  static GameComplete? fromJson(Map<String, dynamic> data) {
    final stars = data['stars'];
    final moves = data['moves'];
    final time = data['timeSeconds'];
    if (stars is! int || stars < 1 || stars > 3) return null;
    if (moves is! int || moves < 0) return null;
    if (time is! int || time < 0) return null;
    return GameComplete(stars: stars, moves: moves, timeSeconds: time);
  }
}

/// Um jogo sem níveis (o quarto da Mia) pediu para guardar o que a criança fez. O conteúdo é do
/// jogo; quem o lê (veja `room_state.dart`) confere cada campo antes de salvar.
class SaveState extends GameMessage {
  const SaveState(this.state);

  /// O estado cabe com folga em 8 KB (são no máximo 40 móveis); mais que isso não é do jogo.
  static const maxEncodedLength = 8192;

  final Map<String, dynamic> state;

  static SaveState? fromJson(Map<String, dynamic> data) {
    final state = data['state'];
    if (state is! Map<String, dynamic>) return null;
    if (jsonEncode(state).length > maxEncodedLength) return null;
    return SaveState(state);
  }
}
