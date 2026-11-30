import 'dart:math';

import 'package:flutter/material.dart';

import '../storage/progress_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'parental_lock.dart';

/// Os números da pergunta, por extenso (de 0 a 9).
const parentalNumberWords = [
  'zero',
  'um',
  'dois',
  'três',
  'quatro',
  'cinco',
  'seis',
  'sete',
  'oito',
  'nove',
];

/// Pergunta de adulto: uma multiplicação escrita por extenso ("Quanto é sete
/// vezes oito?"), com a resposta digitada num teclado de números.
///
/// Quem tem 6 ou 7 anos ainda não multiplica, e quem não lê não entende a
/// pergunta. Como a resposta vai de 9 a 81 e é digitada, chutar não funciona;
/// e 3 erros seguidos travam a pergunta (veja [ParentalLock]).
@immutable
class ParentalChallenge {
  const ParentalChallenge(this.a, this.b);

  factory ParentalChallenge.random(Random random) =>
      ParentalChallenge(3 + random.nextInt(7), 3 + random.nextInt(7)); // 3..9

  final int a;
  final int b;

  int get answer => a * b;

  String get question =>
      'Quanto é ${parentalNumberWords[a]} vezes ${parentalNumberWords[b]}?';
}

/// "1 minuto", "5 minutos": quanto falta para destravar, arredondado para cima.
String lockWaitText(Duration remaining) {
  final minutes = max(1, (remaining.inSeconds / 60).ceil());
  return minutes == 1 ? '1 minuto' : '$minutes minutos';
}

/// Mostra o bloqueio e devolve `true` só se a resposta estiver certa.
///
/// Os erros ficam salvos em [store]: três seguidos travam a pergunta por um
/// tempo, mesmo que ela seja fechada e aberta de novo.
Future<bool> showParentalGate(
  BuildContext context, {
  required ProgressStore store,
  Random? random,
  DateTime Function()? now,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => _ParentalGateDialog(
      store: store,
      random: random ?? Random(),
      now: now ?? DateTime.now,
    ),
  );
  return result ?? false;
}

class _ParentalGateDialog extends StatefulWidget {
  const _ParentalGateDialog({
    required this.store,
    required this.random,
    required this.now,
  });

  final ProgressStore store;
  final Random random;
  final DateTime Function() now;

  @override
  State<_ParentalGateDialog> createState() => _ParentalGateDialogState();
}

class _ParentalGateDialogState extends State<_ParentalGateDialog> {
  /// A resposta tem no máximo 2 algarismos (9 × 9 = 81).
  static const _maxDigits = 2;

  late ParentalChallenge _challenge = ParentalChallenge.random(widget.random);
  String _typed = '';
  String? _error;

  ParentalLock get _lock => widget.store.parentalLock;

  void _type(int digit) {
    if (_typed.length >= _maxDigits) return;
    setState(() => _typed += '$digit');
  }

  void _erase() {
    if (_typed.isEmpty) return;
    setState(() => _typed = _typed.substring(0, _typed.length - 1));
  }

  Future<void> _confirm() async {
    if (_typed.isEmpty) return;
    if (int.parse(_typed) == _challenge.answer) {
      await widget.store.setParentalLock(_lock.succeed());
      if (mounted) Navigator.pop(context, true);
      return;
    }
    final lock = _lock.fail(widget.now());
    await widget.store.setParentalLock(lock);
    if (!mounted) return;
    setState(() {
      // Errou: outra conta, para não dar para ir tentando a mesma
      _challenge = ParentalChallenge.random(widget.random);
      _typed = '';
      _error = lock.attemptsLeft == 1
          ? 'Resposta errada. Resta 1 tentativa.'
          : 'Resposta errada. Restam ${lock.attemptsLeft} tentativas.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _lock.remaining(widget.now());
    return AlertDialog(
      title: const Text('Área dos pais'),
      scrollable: true,
      content: remaining != null
          ? _LockedMessage(remaining: remaining)
          : _question(context),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(remaining != null ? 'Ok' : 'Cancelar'),
        ),
      ],
    );
  }

  Widget _question(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Para continuar, responda:',
          style: text.bodyMedium?.copyWith(color: AppColors.textSecond),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          _challenge.question,
          key: const Key('gate-question'),
          style: text.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          key: const Key('gate-display'),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.textSecond),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Text(
            _typed,
            style: text.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              _error!,
              key: const Key('gate-error'),
              style: text.bodyMedium?.copyWith(color: AppColors.errorText),
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        _Keypad(
          onDigit: _type,
          onErase: _erase,
          onConfirm: _typed.isEmpty ? null : _confirm,
        ),
      ],
    );
  }
}

/// Teclado de números do bloqueio: 1 a 9, apagar, 0 e OK.
class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onDigit,
    required this.onErase,
    required this.onConfirm,
  });

  final ValueChanged<int> onDigit;
  final VoidCallback onErase;
  final VoidCallback? onConfirm;

  static const _keyHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget digit(int n) => OutlinedButton(
      key: Key('gate-key-$n'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(_keyHeight),
      ),
      onPressed: () => onDigit(n),
      child: Text(
        '$n',
        style: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
    final erase = OutlinedButton(
      key: const Key('gate-erase'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(_keyHeight),
      ),
      onPressed: onErase,
      child: const Icon(Icons.backspace_outlined, semanticLabel: 'Apagar'),
    );
    final confirm = FilledButton(
      key: const Key('gate-ok'),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(_keyHeight),
      ),
      onPressed: onConfirm,
      child: const Text('OK'),
    );
    final rows = [
      [digit(1), digit(2), digit(3)],
      [digit(4), digit(5), digit(6)],
      [digit(7), digit(8), digit(9)],
      [erase, digit(0), confirm],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                for (final key in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: key,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// O bloqueio travado: diz quanto falta, sem pergunta.
class _LockedMessage extends StatelessWidget {
  const _LockedMessage({required this.remaining});

  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Text(
      'Muitas respostas erradas. Tente de novo daqui a '
      '${lockWaitText(remaining)}.',
      key: const Key('gate-locked'),
      style: text.bodyLarge?.copyWith(color: AppColors.textPrimary),
    );
  }
}
