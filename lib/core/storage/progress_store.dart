import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../modules/age_group.dart';
import '../../modules/game_module.dart';
import '../widgets/parental_lock.dart';

/// Melhor resultado de um jogo numa dificuldade.
@immutable
class GameRecord {
  const GameRecord({
    required this.stars,
    required this.moves,
    required this.timeSeconds,
    required this.timesPlayed,
  });

  final int stars;
  final int moves;
  final int timeSeconds;
  final int timesPlayed;

  /// Mesma regra do jogo (memory-logic.js → isNewRecord): mais estrelas
  /// vencem; com as mesmas estrelas, menos jogadas.
  bool isBeatenBy({required int stars, required int moves}) =>
      stars != this.stars ? stars > this.stars : moves < this.moves;

  Map<String, dynamic> toJson() => {
    'stars': stars,
    'moves': moves,
    'timeSeconds': timeSeconds,
    'timesPlayed': timesPlayed,
  };

  static GameRecord? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final stars = json['stars'];
    final moves = json['moves'];
    final time = json['timeSeconds'];
    final played = json['timesPlayed'];
    if (stars is! int || moves is! int || time is! int || played is! int) {
      return null;
    }
    return GameRecord(
      stars: stars,
      moves: moves,
      timeSeconds: time,
      timesPlayed: played,
    );
  }
}

/// Progresso (recordes por jogo e dificuldade) e preferências do app,
/// salvos no aparelho com shared_preferences.
///
/// É um [ChangeNotifier]: a Home e a Área dos pais se atualizam sozinhas
/// quando um recorde é salvo ou uma preferência muda.
class ProgressStore extends ChangeNotifier {
  /// [now] é o relógio usado para calcular a idade (os testes trocam).
  ProgressStore(this._prefs, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static Future<ProgressStore> load({DateTime Function()? now}) async =>
      ProgressStore(await SharedPreferences.getInstance(), now: now);

  final SharedPreferences _prefs;
  final DateTime Function() _now;

  /// Data de nascimento da criança, como "2020-03-12". Só fica no aparelho.
  static const birthDateKey = 'child.birthDate';

  /// Se a pergunta da primeira abertura já foi respondida (ou pulada).
  static const childAskedKey = 'child.asked';

  static const _soundKey = 'settings.sound';
  static const _voiceKey = 'settings.voice';
  static const _progressPrefix = 'progress.';
  static const _outfitKey = 'outfit.worn';
  static const _statePrefix = 'state.';
  static const _gateFailuresKey = 'gate.failures';
  static const _gateLockoutsKey = 'gate.lockouts';
  static const _gateLockedUntilKey = 'gate.lockedUntil';

  static String _recordKey(String gameId, GameDifficulty difficulty) =>
      '$_progressPrefix$gameId.${difficulty.name}';

  // ── Preferências ────────────────────────────────────────────────────────────

  /// Efeitos sonoros dos jogos.
  bool get soundEnabled => _prefs.getBool(_soundKey) ?? true;

  /// Narração por voz.
  bool get voiceEnabled => _prefs.getBool(_voiceKey) ?? true;

  Future<void> setSoundEnabled(bool value) async {
    await _prefs.setBool(_soundKey, value);
    notifyListeners();
  }

  Future<void> setVoiceEnabled(bool value) async {
    await _prefs.setBool(_voiceKey, value);
    notifyListeners();
  }

  // ── Criança ─────────────────────────────────────────────────────────────────

  /// Se a pergunta da data de nascimento já apareceu (respondida ou pulada).
  /// Enquanto não, o app abre nela em vez da Home.
  bool get childAsked => _prefs.getBool(childAskedKey) ?? false;

  /// Data de nascimento da criança, ou `null` se os pais não informaram. Fica
  /// fora do prefixo `progress.`: apagar o progresso não apaga a data.
  DateTime? get birthDate {
    final raw = _prefs.getString(birthDateKey);
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null; // dado corrompido não derruba o app
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  /// O dia de hoje, sem horário (pelo relógio do store).
  DateTime get today {
    final now = _now();
    return DateTime(now.year, now.month, now.day);
  }

  /// Idade de hoje, calculada pela data de nascimento (sobe sozinha no
  /// aniversário). `null` sem data.
  int? get childAge {
    final birth = birthDate;
    return birth == null ? null : ageOn(birth, today);
  }

  /// A faixa de idade de hoje, ou `null` sem data (o app fica como era antes:
  /// todos os jogos na ordem de sempre, começando no nível 1).
  AgeGroup? get ageGroup {
    final age = childAge;
    return age == null ? null : ageGroupFor(age);
  }

  /// Guarda a data de nascimento (só o dia, sem horário). `null` apaga a data.
  /// Nos dois casos a pergunta da primeira abertura não volta.
  Future<void> setBirthDate(DateTime? date) async {
    if (date == null) {
      await _prefs.remove(birthDateKey);
    } else {
      final day =
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';
      await _prefs.setString(birthDateKey, day);
    }
    await _prefs.setBool(childAskedKey, true);
    notifyListeners();
  }

  /// Pula a pergunta da primeira abertura sem informar a data (dá para
  /// informar depois na Área dos pais).
  Future<void> skipBirthDate() async {
    await _prefs.setBool(childAskedKey, true);
    notifyListeners();
  }

  // ── Guarda-roupa ────────────────────────────────────────────────────────────

  /// Os ids dos acessórios que a Mia veste (veja `outfit_progress.dart`, que só mostra os abertos).
  List<String> get wornOutfitIds =>
      _prefs.getStringList(_outfitKey) ?? const [];

  Future<void> setWornOutfitIds(List<String> ids) async {
    await _prefs.setStringList(_outfitKey, ids);
    notifyListeners();
  }

  // ── Estado de um jogo livre ─────────────────────────────────────────────────

  /// O que um jogo sem níveis guardou (o quarto da Mia: um JSON), ou `null`. Fica fora do prefixo
  /// `progress.`: apagar o progresso não apaga o quarto (os móveis fechados é que saem dele ao ler).
  String? gameState(String gameId) => _prefs.getString('$_statePrefix$gameId');

  Future<void> setGameState(String gameId, String json) async {
    await _prefs.setString('$_statePrefix$gameId', json);
    notifyListeners();
  }

  // ── Bloqueio parental ───────────────────────────────────────────────────────

  /// Os erros e as travas do bloqueio parental. Ficam fora do prefixo
  /// `progress.`: apagar o progresso não zera as travas.
  ParentalLock get parentalLock {
    final until = _prefs.getInt(_gateLockedUntilKey);
    return ParentalLock(
      failures: _prefs.getInt(_gateFailuresKey) ?? 0,
      lockouts: _prefs.getInt(_gateLockoutsKey) ?? 0,
      lockedUntil: until == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(until),
    );
  }

  Future<void> setParentalLock(ParentalLock lock) async {
    await _prefs.setInt(_gateFailuresKey, lock.failures);
    await _prefs.setInt(_gateLockoutsKey, lock.lockouts);
    final until = lock.lockedUntil;
    if (until == null) {
      await _prefs.remove(_gateLockedUntilKey);
    } else {
      await _prefs.setInt(_gateLockedUntilKey, until.millisecondsSinceEpoch);
    }
  }

  // ── Progresso ───────────────────────────────────────────────────────────────

  GameRecord? record(String gameId, GameDifficulty difficulty) {
    final raw = _prefs.getString(_recordKey(gameId, difficulty));
    if (raw == null) return null;
    try {
      return GameRecord.fromJson(jsonDecode(raw));
    } on FormatException {
      return null; // dado corrompido não derruba o app
    }
  }

  /// Registra uma partida concluída e devolve `true` se ela bateu o recorde.
  /// A primeira partida vira o recorde, mas não conta como "novo recorde".
  Future<bool> saveResult({
    required String gameId,
    required GameDifficulty difficulty,
    required int stars,
    required int moves,
    required int timeSeconds,
  }) async {
    final previous = record(gameId, difficulty);
    final beaten =
        previous != null && previous.isBeatenBy(stars: stars, moves: moves);
    final keepNew = previous == null || beaten;

    final updated = GameRecord(
      stars: keepNew ? stars : previous.stars,
      moves: keepNew ? moves : previous.moves,
      timeSeconds: keepNew ? timeSeconds : previous.timeSeconds,
      timesPlayed: (previous?.timesPlayed ?? 0) + 1,
    );
    await _prefs.setString(
      _recordKey(gameId, difficulty),
      jsonEncode(updated.toJson()),
    );
    notifyListeners();
    return beaten;
  }

  /// Apaga todos os recordes (as preferências continuam).
  Future<void> clearProgress() async {
    final keys = _prefs.getKeys().where((k) => k.startsWith(_progressPrefix));
    for (final key in keys.toList()) {
      await _prefs.remove(key);
    }
    notifyListeners();
  }
}
