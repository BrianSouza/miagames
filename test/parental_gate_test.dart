import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miagames/core/storage/progress_store.dart';
import 'package:miagames/core/widgets/parental_gate.dart';
import 'package:miagames/core/widgets/parental_lock.dart';

import 'test_helpers.dart';

void main() {
  group('pergunta', () {
    test('multiplicação de 3 a 9, escrita por extenso, sem algarismos', () {
      for (var seed = 0; seed < 300; seed++) {
        final c = ParentalChallenge.random(Random(seed));
        expect(c.a, inInclusiveRange(3, 9));
        expect(c.b, inInclusiveRange(3, 9));
        expect(c.answer, c.a * c.b);
        expect(c.answer, inInclusiveRange(9, 81));
        expect(c.question, isNot(matches(RegExp(r'\d'))));
        expect(answerOf(c.question), c.answer);
      }
    });

    test('a espera é dita em minutos, arredondada para cima', () {
      expect(lockWaitText(const Duration(seconds: 5)), '1 minuto');
      expect(lockWaitText(const Duration(seconds: 60)), '1 minuto');
      expect(lockWaitText(const Duration(seconds: 61)), '2 minutos');
      expect(lockWaitText(const Duration(minutes: 15)), '15 minutos');
    });
  });

  group('trava', () {
    final t0 = DateTime(2026, 11, 30, 10);

    test('3 erros seguidos travam por 1 minuto; depois por 5 e por 15', () {
      var lock = const ParentalLock();
      lock = lock.fail(t0).fail(t0);
      expect(lock.isLocked(t0), isFalse);
      expect(lock.attemptsLeft, 1);

      lock = lock.fail(t0);
      expect(lock.remaining(t0), const Duration(minutes: 1));
      expect(lock.isLocked(t0.add(const Duration(seconds: 59))), isTrue);
      expect(lock.isLocked(t0.add(const Duration(minutes: 1))), isFalse);
      expect(lock.attemptsLeft, 3, reason: 'a trava zera os erros');

      final t1 = t0.add(const Duration(minutes: 2));
      lock = lock.fail(t1).fail(t1).fail(t1);
      expect(lock.remaining(t1), const Duration(minutes: 5));

      final t2 = t1.add(const Duration(minutes: 6));
      lock = lock.fail(t2).fail(t2).fail(t2);
      expect(lock.remaining(t2), const Duration(minutes: 15));

      final t3 = t2.add(const Duration(minutes: 16));
      lock = lock.fail(t3).fail(t3).fail(t3);
      expect(
        lock.remaining(t3),
        const Duration(minutes: 15),
        reason: 'a trava não passa de 15 minutos',
      );
    });

    test('um acerto zera erros e travas', () {
      final lock = const ParentalLock().fail(t0).fail(t0).fail(t0).succeed();
      expect(lock, const ParentalLock());
    });

    test('relógio que voltou no tempo não deixa travado para sempre', () {
      final lock = ParentalLock(
        lockouts: 1,
        lockedUntil: t0.add(const Duration(days: 3)),
      );
      expect(lock.isLocked(t0), isFalse);
    });

    test('fica salva no aparelho', () async {
      final store = await memoryStore();
      expect(store.parentalLock, const ParentalLock());

      final locked = const ParentalLock().fail(t0).fail(t0).fail(t0);
      await store.setParentalLock(locked);
      expect(store.parentalLock, locked);

      await store.clearProgress();
      expect(store.parentalLock, locked, reason: 'apagar progresso não zera');

      await store.setParentalLock(locked.succeed());
      expect(store.parentalLock, const ParentalLock());
    });
  });

  group('diálogo', () {
    late ProgressStore store;
    late DateTime clock;
    late List<bool> results; // o que cada abertura do bloqueio devolveu

    setUp(() async {
      store = await memoryStore();
      clock = DateTime(2026, 11, 30, 10);
      results = [];
    });

    /// Monta um botão que abre o bloqueio e já abre uma vez.
    Future<void> mountAndOpen(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await showParentalGate(
                  context,
                  store: store,
                  random: Random(7),
                  now: () => clock,
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await open(tester);
    }

    testWidgets('resposta certa libera', (tester) async {
      await mountAndOpen(tester);

      expect(find.textContaining('vezes'), findsOneWidget);
      await typeAnswer(tester, answerOf(shownQuestion(tester)));

      expect(results, [true]);
      expect(store.parentalLock, const ParentalLock());
    });

    testWidgets('resposta errada troca a conta e avisa quantas restam', (
      tester,
    ) async {
      await mountAndOpen(tester);

      await typeAnswer(tester, answerOf(shownQuestion(tester)) + 1);

      expect(find.byKey(const Key('gate-question')), findsOneWidget);
      expect(
        find.text('Resposta errada. Restam 2 tentativas.'),
        findsOneWidget,
      );
      expect(store.parentalLock.failures, 1);
      expect(results, isEmpty, reason: 'o diálogo continua aberto');
    });

    testWidgets('apagar corrige o que foi digitado', (tester) async {
      await mountAndOpen(tester);

      await tester.tap(find.byKey(const Key('gate-key-9')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('gate-erase')));
      await tester.pump();
      await typeAnswer(tester, answerOf(shownQuestion(tester)));

      expect(results, [true]);
    });

    testWidgets('3 erros travam, e fechar e abrir de novo não destrava', (
      tester,
    ) async {
      await mountAndOpen(tester);

      for (var i = 0; i < 3; i++) {
        await typeAnswer(tester, answerOf(shownQuestion(tester)) + 1);
      }
      expect(find.byKey(const Key('gate-locked')), findsOneWidget);
      expect(find.textContaining('1 minuto'), findsOneWidget);
      expect(find.byKey(const Key('gate-question')), findsNothing);

      await tester.tap(find.text('Ok'));
      await tester.pumpAndSettle();
      expect(results, [false]);

      // Reabre ainda travado: nem aparece a pergunta
      await open(tester);
      expect(find.byKey(const Key('gate-locked')), findsOneWidget);
      expect(find.byKey(const Key('gate-question')), findsNothing);
      await tester.tap(find.text('Ok'));
      await tester.pumpAndSettle();

      // Passou o minuto: a pergunta volta
      clock = clock.add(const Duration(minutes: 1));
      await open(tester);
      expect(find.byKey(const Key('gate-question')), findsOneWidget);
    });

    testWidgets('cancelar não conta como erro', (tester) async {
      await mountAndOpen(tester);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(results, [false]);
      expect(store.parentalLock, const ParentalLock());
    });
  });
}

Future<void> open(WidgetTester tester) async {
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}
