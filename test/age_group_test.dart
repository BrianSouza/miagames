import 'package:flutter_test/flutter_test.dart';
import 'package:miagames/core/storage/progress_store.dart';
import 'package:miagames/modules/age_group.dart';
import 'package:miagames/modules/game_module.dart';
import 'package:miagames/modules/game_registry.dart';
import 'package:miagames/modules/level_progress.dart';

import 'test_helpers.dart';

void main() {
  group('idade pela data de nascimento', () {
    final birth = DateTime(2020, 3, 10);

    test('faz aniversário no dia, não antes', () {
      expect(ageOn(birth, DateTime(2026, 3, 9)), 5);
      expect(ageOn(birth, DateTime(2026, 3, 10)), 6);
      expect(ageOn(birth, DateTime(2026, 12, 31)), 6);
      expect(ageOn(birth, DateTime(2026, 2, 28)), 5);
    });

    test('29 de fevereiro faz aniversário em 1º de março', () {
      final leap = DateTime(2020, 2, 29);
      expect(ageOn(leap, DateTime(2025, 2, 28)), 4);
      expect(ageOn(leap, DateTime(2025, 3, 1)), 5);
      expect(ageOn(leap, DateTime(2024, 2, 29)), 4);
    });

    test('"1 ano", "5 anos"', () {
      expect(ageText(1), '1 ano');
      expect(ageText(5), '5 anos');
    });
  });

  group('faixas', () {
    test('até 5 anos é a primeira; 6 ou mais, a segunda', () {
      for (final age in [2, 3, 4, 5]) {
        expect(ageGroupFor(age), AgeGroup.early, reason: '$age anos');
      }
      for (final age in [6, 7, 8, 9]) {
        expect(ageGroupFor(age), AgeGroup.reader, reason: '$age anos');
      }
    });

    test('nomes para os pais', () {
      expect(AgeGroup.early.label, '4 e 5 anos');
      expect(AgeGroup.reader.label, '6 e 7 anos');
    });
  });

  group('data de nascimento no aparelho', () {
    DateTime Function() at(DateTime day) =>
        () => day;

    test('começa sem data e sem a pergunta respondida', () async {
      final store = await memoryStore({ProgressStore.childAskedKey: false});
      expect(store.childAsked, isFalse);
      expect(store.birthDate, isNull);
      expect(store.childAge, isNull);
      expect(store.ageGroup, isNull);
    });

    test('salvar guarda só o dia, responde a pergunta e avisa', () async {
      final store = await memoryStore({
        ProgressStore.childAskedKey: false,
      }, at(DateTime(2026, 6, 15)));
      var notified = 0;
      store.addListener(() => notified++);

      await store.setBirthDate(DateTime(2021, 8, 1, 14, 30));

      expect(store.birthDate, DateTime(2021, 8, 1));
      expect(store.childAsked, isTrue);
      expect(store.childAge, 4);
      expect(store.ageGroup, AgeGroup.early);
      expect(notified, 1);

      final reopened = await ProgressStore.load();
      expect(reopened.birthDate, DateTime(2021, 8, 1));
    });

    test('a idade sobe sozinha no aniversário', () async {
      var today = DateTime(2026, 7, 31);
      final store = await memoryStore({
        ProgressStore.birthDateKey: '2020-08-01',
      }, () => today);

      expect(store.childAge, 5);
      expect(store.ageGroup, AgeGroup.early);

      today = DateTime(2026, 8, 1);
      expect(store.childAge, 6);
      expect(store.ageGroup, AgeGroup.reader);
    });

    test('pular responde a pergunta sem guardar data', () async {
      final store = await memoryStore({ProgressStore.childAskedKey: false});
      await store.skipBirthDate();
      expect(store.childAsked, isTrue);
      expect(store.birthDate, isNull);
    });

    test('remover a data não traz a pergunta de volta', () async {
      final store = await memoryStore({
        ProgressStore.birthDateKey: '2020-08-01',
      });
      await store.setBirthDate(null);
      expect(store.birthDate, isNull);
      expect(store.childAsked, isTrue);
    });

    test('apagar o progresso não apaga a data', () async {
      final store = await memoryStore({
        ProgressStore.birthDateKey: '2020-08-01',
      });
      await store.clearProgress();
      expect(store.birthDate, DateTime(2020, 8, 1));
    });

    test('data corrompida conta como sem data', () async {
      final store = await memoryStore({
        ProgressStore.birthDateKey: 'não é data',
      });
      expect(store.birthDate, isNull);
      expect(store.ageGroup, isNull);
    });
  });

  group('jogos por faixa (tabela da proposta)', () {
    GameModule game(String id) => findGameById(id)!;

    test('6 e 7 anos começam no 3, a caixa no 2, a leitura no 1', () {
      for (final id in ['memory', 'which-letter', 'how-many']) {
        expect(
          game(id).startLevelFor(AgeGroup.reader),
          GameDifficulty.level3,
          reason: id,
        );
      }
      for (final id in ['paint', 'puzzle']) {
        expect(
          game(id).startLevelFor(AgeGroup.reader),
          GameDifficulty.level3,
          reason: id,
        );
      }
      expect(
        game('sort-box').startLevelFor(AgeGroup.reader),
        GameDifficulty.level2,
      );
      for (final id in ['missing-syllable', 'build-word']) {
        expect(
          game(id).startLevelFor(AgeGroup.reader),
          GameDifficulty.level1,
          reason: id,
        );
      }
    });

    test('4 e 5 anos, e sem idade, tudo começa no 1', () {
      for (final g in gameRegistry) {
        expect(g.startLevelFor(AgeGroup.early), GameDifficulty.level1);
        expect(g.startLevelFor(null), GameDifficulty.level1);
      }
    });

    test('idades de 4 a 7; leitura a partir de 5', () {
      for (final g in gameRegistry) {
        final reading = g.id == 'missing-syllable' || g.id == 'build-word';
        expect(g.ageRange, reading ? [5, 7] : [4, 7], reason: g.id);
      }
    });

    test('Home sem idade: a ordem do registry', () {
      expect(gamesForHome(null), gameRegistry);
    });

    test('Home 4 e 5: leitura no fim, nenhum jogo some', () {
      final ids = gamesForHome(AgeGroup.early).map((g) => g.id).toList();
      expect(ids, [
        'memory',
        'which-letter',
        'how-many',
        'paint',
        'sort-box',
        'puzzle',
        'mia-room',
        'missing-syllable',
        'build-word',
      ]);
    });

    test('Home 6 e 7: leitura no topo, nenhum jogo some', () {
      final ids = gamesForHome(AgeGroup.reader).map((g) => g.id).toList();
      expect(ids, [
        'missing-syllable',
        'build-word',
        'memory',
        'which-letter',
        'how-many',
        'paint',
        'sort-box',
        'puzzle',
        'mia-room',
      ]);
    });
  });

  group('níveis abertos por faixa', () {
    final memory = findGameById('memory')!;

    Future<ProgressStore> storeFor(String birthDate) => memoryStore({
      ProgressStore.birthDateKey: birthDate,
    }, () => DateTime(2026, 6, 15));

    test('6 e 7 anos: 1 a 3 abertos, a Mia sugere o 3', () async {
      final store = await storeFor('2019-01-20');
      expect(unlockedLevels(store, memory), [
        GameDifficulty.level1,
        GameDifficulty.level2,
        GameDifficulty.level3,
      ]);
      expect(recommendedDifficulty(store, memory), GameDifficulty.level3);
    });

    test('6 e 7 anos: 2 estrelas no 3 abrem o 4, como sempre', () async {
      final store = await storeFor('2019-01-20');
      await store.saveResult(
        gameId: memory.id,
        difficulty: GameDifficulty.level3,
        stars: 2,
        moves: 10,
        timeSeconds: 30,
      );
      expect(isUnlocked(store, memory, GameDifficulty.level4), isTrue);
      expect(isUnlocked(store, memory, GameDifficulty.level5), isFalse);
    });

    test('6 e 7 anos: Na caixa certa abre até o 2', () async {
      final store = await storeFor('2019-01-20');
      expect(unlockedCount(store, findGameById('sort-box')!), 2);
    });

    test('4 e 5 anos: só o 1, como antes', () async {
      final store = await storeFor('2021-08-01');
      expect(unlockedLevels(store, memory), [GameDifficulty.level1]);
    });

    test('o quarto da Mia, sem níveis, não muda', () async {
      final store = await storeFor('2019-01-20');
      final room = findGameById('mia-room')!;
      expect(unlockedLevels(store, room), isEmpty);
      expect(isUnlocked(store, room, GameDifficulty.level1), isFalse);
    });
  });
}
