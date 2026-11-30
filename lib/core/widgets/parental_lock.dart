import 'dart:math';

import 'package:flutter/foundation.dart';

/// Quantas respostas erradas seguidas o bloqueio parental aceita antes de travar.
const parentalMaxFailures = 3;

/// Quanto tempo o bloqueio fica travado: a primeira trava dura 1 minuto, a
/// segunda 5 e as seguintes 15. Uma resposta certa zera tudo.
const parentalLockDurations = [
  Duration(minutes: 1),
  Duration(minutes: 5),
  Duration(minutes: 15),
];

/// O estado do bloqueio parental entre uma tentativa e outra: os erros
/// seguidos, quantas vezes ele já travou e até quando está travado.
///
/// Fica salvo no aparelho (veja `ProgressStore.parentalLock`): fechar a
/// pergunta e abrir de novo não zera os erros, então chutar não adianta.
@immutable
class ParentalLock {
  const ParentalLock({this.failures = 0, this.lockouts = 0, this.lockedUntil});

  /// Respostas erradas seguidas desde a última trava (ou desde o último acerto).
  final int failures;

  /// Quantas vezes travou desde o último acerto: cada trava nova dura mais.
  final int lockouts;

  /// Até quando a pergunta fica fechada (`null`: não está travado).
  final DateTime? lockedUntil;

  /// Quanto falta para destravar, ou `null` se já pode tentar.
  ///
  /// Se faltar mais que a trava mais longa, o relógio do aparelho voltou no
  /// tempo; nesse caso não trava, para o adulto não ficar preso.
  Duration? remaining(DateTime now) {
    final until = lockedUntil;
    if (until == null || !now.isBefore(until)) return null;
    final left = until.difference(now);
    return left > parentalLockDurations.last ? null : left;
  }

  bool isLocked(DateTime now) => remaining(now) != null;

  /// Quantas tentativas ainda cabem antes da próxima trava.
  int get attemptsLeft => parentalMaxFailures - failures;

  /// Uma resposta errada: no terceiro erro seguido, trava.
  ParentalLock fail(DateTime now) {
    final next = failures + 1;
    if (next < parentalMaxFailures) {
      return ParentalLock(
        failures: next,
        lockouts: lockouts,
        lockedUntil: lockedUntil,
      );
    }
    final duration =
        parentalLockDurations[min(lockouts, parentalLockDurations.length - 1)];
    return ParentalLock(lockouts: lockouts + 1, lockedUntil: now.add(duration));
  }

  /// Uma resposta certa zera os erros e as travas.
  ParentalLock succeed() => const ParentalLock();

  @override
  bool operator ==(Object other) =>
      other is ParentalLock &&
      other.failures == failures &&
      other.lockouts == lockouts &&
      other.lockedUntil == lockedUntil;

  @override
  int get hashCode => Object.hash(failures, lockouts, lockedUntil);
}
