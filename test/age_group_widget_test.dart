import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miagames/app.dart';
import 'package:miagames/core/storage/progress_store.dart';
import 'package:miagames/core/widgets/game_tile.dart';
import 'package:miagames/core/widgets/mia_avatar.dart';
import 'package:miagames/modules/game_registry.dart';
import 'package:miagames/screens/birth_date_screen.dart';

import 'fake_narrator.dart';
import 'test_helpers.dart';

/// A faixa de idade: a data de nascimento pedida na primeira abertura, a ordem
/// dos jogos na Home, o nível onde a trilha começa e a Área dos pais.
void main() {
  // Relógio fixo: as idades dos testes não mudam com o dia em que rodam
  final today = DateTime(2026, 6, 15);
  DateTime clock() => today;

  late FakeNarrator narrator;
  late ProgressStore store;

  setUp(() {
    narrator = FakeNarrator();
  });

  Widget app() => MiaGamesApp(narrator: narrator, store: store);

  /// Tela alta: a grade e as listas são preguiçosas e só constroem o que cabe
  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Escolhe [option] numa das listas (dia, mês ou ano) da data.
  Future<void> pick(WidgetTester tester, String key, String option) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    // a lista aberta fica por cima: o último texto igual é o dela
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> pickDate(
    WidgetTester tester,
    String day,
    String month,
    String year,
  ) async {
    await pick(tester, 'birth-day', day);
    await pick(tester, 'birth-month', month);
    await pick(tester, 'birth-year', year);
  }

  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const Key('birth-save')))
          .onPressed !=
      null;

  String summary(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('birth-summary'))).data!;

  List<String> homeOrder(WidgetTester tester) => tester
      .widgetList<GameTile>(find.byType(GameTile))
      .map((t) => t.game.id)
      .toList();

  Future<void> openParentsArea(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Área dos pais'));
    await tester.pumpAndSettle();
    await typeAnswer(tester, answerOf(shownQuestion(tester)));
  }

  group('primeira abertura', () {
    setUp(() async {
      store = await memoryStore({ProgressStore.childAskedKey: false}, clock);
    });

    testWidgets('pede a data de nascimento antes da Home', (tester) async {
      await tester.pumpWidget(app());

      expect(find.byType(BirthDateScreen), findsOneWidget);
      expect(find.byType(GameTile), findsNothing);
      expect(find.text('Antes de brincar'), findsOneWidget);
      expect(saveEnabled(tester), isFalse, reason: 'sem data, não salva');
      expect(narrator.spoken, isEmpty, reason: 'a tela é para os pais');
    });

    testWidgets('pular leva à Home, sem data, e a pergunta não volta', (
      tester,
    ) async {
      tall(tester);
      await tester.pumpWidget(app());

      await tester.tap(find.byKey(const Key('birth-skip')));
      await tester.pumpAndSettle();

      expect(find.byType(BirthDateScreen), findsNothing);
      expect(store.childAsked, isTrue);
      expect(store.birthDate, isNull);
      expect(homeOrder(tester), gameRegistry.map((g) => g.id).toList());

      // reabrir o app: direto na Home
      final reopened = await ProgressStore.load(now: clock);
      expect(reopened.childAsked, isTrue);
    });

    testWidgets('com a data, mostra a idade e a faixa, e salva', (
      tester,
    ) async {
      tall(tester);
      await tester.pumpWidget(app());

      await pickDate(tester, '10', 'março', '2020');

      expect(summary(tester), '6 anos · jogos e níveis de 6 e 7 anos');
      expect(saveEnabled(tester), isTrue);

      await tester.tap(find.byKey(const Key('birth-save')));
      await tester.pumpAndSettle();

      expect(store.birthDate, DateTime(2020, 3, 10));
      expect(store.childAge, 6);
      expect(find.byType(BirthDateScreen), findsNothing);
      // 6 e 7 anos: os jogos de leitura sobem para o começo
      expect(homeOrder(tester).take(2), ['missing-syllable', 'build-word']);
    });

    testWidgets('uma data que não existe não salva', (tester) async {
      tall(tester);
      await tester.pumpWidget(app());

      await pickDate(tester, '30', 'fevereiro', '2021');

      expect(summary(tester), 'Essa data não existe.');
      expect(saveEnabled(tester), isFalse);
    });

    testWidgets('uma data depois de hoje não salva', (tester) async {
      tall(tester);
      await tester.pumpWidget(app());

      // hoje é 15/06/2026 no relógio do teste
      await pickDate(tester, '20', 'junho', '2026');

      expect(summary(tester), 'Essa data ainda não chegou.');
      expect(saveEnabled(tester), isFalse);
    });
  });

  group('Home e trilha por faixa', () {
    testWidgets('4 e 5 anos: os jogos de leitura vão para o fim', (
      tester,
    ) async {
      tall(tester);
      store = await memoryStore({
        ProgressStore.birthDateKey: '2021-08-01',
      }, clock);
      await tester.pumpWidget(app());

      final order = homeOrder(tester);
      expect(order.length, gameRegistry.length, reason: 'nenhum jogo some');
      expect(order.skip(order.length - 2), ['missing-syllable', 'build-word']);
      expect(order.first, 'memory');
    });

    testWidgets('6 e 7 anos: a trilha da Memória já vem aberta até o 3', (
      tester,
    ) async {
      // a Memória desce para a segunda fileira: tela alta para ela ser construída
      tall(tester);
      store = await memoryStore({
        ProgressStore.birthDateKey: '2019-01-20',
      }, clock);
      await tester.pumpWidget(app());

      await tester.tap(find.text('Jogo da Memória'));
      await tester.pumpAndSettle();

      // 1, 2 e 3 abertos: só 4, 5 e 6 têm cadeado
      expect(find.byIcon(Icons.lock_rounded), findsNWidgets(3));
      // e a Mia sugere o 3
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('level-3')),
          matching: find.byType(MiaAvatar),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sem data: tudo como antes, só o nível 1 aberto', (
      tester,
    ) async {
      store = await memoryStore({}, clock);
      await tester.pumpWidget(app());

      await tester.tap(find.text('Jogo da Memória'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.lock_rounded), findsNWidgets(5));
    });
  });

  group('Área dos pais', () {
    testWidgets('mostra a data, a idade e a faixa', (tester) async {
      store = await memoryStore({
        ProgressStore.birthDateKey: '2021-08-01',
      }, clock);
      await tester.pumpWidget(app());
      await openParentsArea(tester);

      expect(
        find.text('01/08/2021 · 4 anos · jogos e níveis de 4 e 5 anos'),
        findsOneWidget,
      );
      expect(find.text('Mudar'), findsOneWidget);
    });

    testWidgets('sem data, oferece informar', (tester) async {
      tall(tester);
      store = await memoryStore({}, clock);
      await tester.pumpWidget(app());
      await openParentsArea(tester);

      expect(
        find.text('Não informada: todos os jogos começam no nível 1'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('birth-edit')));
      await tester.pumpAndSettle();
      await pickDate(tester, '5', 'maio', '2020');
      await tester.tap(find.byKey(const Key('birth-save')));
      await tester.pumpAndSettle();

      expect(store.birthDate, DateTime(2020, 5, 5));
      expect(
        find.text('05/05/2020 · 6 anos · jogos e níveis de 6 e 7 anos'),
        findsOneWidget,
      );
    });

    testWidgets('dá para mudar o ano', (tester) async {
      tall(tester);
      store = await memoryStore({
        ProgressStore.birthDateKey: '2021-08-01',
      }, clock);
      await tester.pumpWidget(app());
      await openParentsArea(tester);

      await tester.tap(find.byKey(const Key('birth-edit')));
      await tester.pumpAndSettle();
      // a data salva já vem escolhida
      expect(summary(tester), '4 anos · jogos e níveis de 4 e 5 anos');
      await pick(tester, 'birth-year', '2019');
      await tester.tap(find.byKey(const Key('birth-save')));
      await tester.pumpAndSettle();

      expect(store.birthDate, DateTime(2019, 8, 1));
      expect(store.childAge, 6);
    });

    testWidgets('remover a data volta ao comportamento sem idade', (
      tester,
    ) async {
      store = await memoryStore({
        ProgressStore.birthDateKey: '2021-08-01',
      }, clock);
      await tester.pumpWidget(app());
      await openParentsArea(tester);

      await tester.tap(find.byKey(const Key('birth-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('birth-remove')));
      await tester.pumpAndSettle();

      expect(store.birthDate, isNull);
      expect(store.ageGroup, isNull);
      expect(
        find.text('Não informada: todos os jogos começam no nível 1'),
        findsOneWidget,
      );
    });
  });
}
