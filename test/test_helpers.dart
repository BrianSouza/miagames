import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miagames/core/storage/progress_store.dart';
import 'package:miagames/core/widgets/parental_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ProgressStore sobre um shared_preferences em memória.
Future<ProgressStore> memoryStore([
  Map<String, Object> initial = const {},
]) async {
  SharedPreferences.setMockInitialValues(initial);
  return ProgressStore.load();
}

/// A resposta da pergunta mostrada: "Quanto é sete vezes oito?" → 56.
int answerOf(String question) {
  final words = RegExp(r'é (\S+) vezes (\S+)\?').firstMatch(question)!;
  return parentalNumberWords.indexOf(words[1]!) *
      parentalNumberWords.indexOf(words[2]!);
}

/// Digita [value] no teclado do bloqueio e confirma.
Future<void> typeAnswer(WidgetTester tester, int value) async {
  for (final digit in '$value'.split('')) {
    await tester.tap(find.byKey(Key('gate-key-$digit')));
    await tester.pump();
  }
  await tester.tap(find.byKey(const Key('gate-ok')));
  await tester.pumpAndSettle();
}

String shownQuestion(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('gate-question'))).data!;
