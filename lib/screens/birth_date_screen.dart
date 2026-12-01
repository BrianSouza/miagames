import 'package:flutter/material.dart';

import '../core/storage/progress_store.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/widgets/mia_avatar.dart';
import '../modules/age_group.dart';

/// Nomes dos meses, para a escolha da data
const monthNames = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

/// Quantos anos para trás a escolha do ano oferece (o app é para 4 a 7 anos;
/// sobra folga dos dois lados).
const birthYearsBack = 12;

/// "12/03/2020"
String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// O que a data muda no app, numa linha: "5 anos · jogos e níveis de 4 e 5
/// anos".
String ageSummary(DateTime birthDate, DateTime today) {
  final age = ageOn(birthDate, today);
  return '${ageText(age)} · jogos e níveis de ${ageGroupFor(age).label}';
}

/// Primeira abertura do app: pede aos pais a data de nascimento da criança.
/// Dá para pular; aí o app fica como antes (todos os jogos, começando no
/// nível 1) e a data pode ser informada depois na Área dos pais.
///
/// A data só fica no aparelho: o app não tem acesso à internet.
class BirthDateScreen extends StatelessWidget {
  const BirthDateScreen({super.key, required this.store});

  final ProgressStore store;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: MiaAvatar(pose: MiaPose.wave, size: 112)),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Antes de brincar',
                    textAlign: TextAlign.center,
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Qual é a data de nascimento da criança? Com ela, o app '
                    'mostra primeiro os jogos da idade dela e já abre os '
                    'níveis certos.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  BirthDateForm(
                    today: store.today,
                    saveLabel: 'Começar',
                    onSave: store.setBirthDate,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const Key('birth-skip'),
                    onPressed: store.skipBirthDate,
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(
                        AppSpacing.touchTarget,
                      ),
                    ),
                    child: const Text('Pular por agora'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'A data fica guardada só neste aparelho. Dá para mudar '
                    'depois na Área dos pais (a engrenagem da tela inicial).',
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.textSecond,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dia, mês e ano da data de nascimento, com a idade e a faixa que ela dá. O
/// botão só fica ativo com uma data que existe e que já passou.
class BirthDateForm extends StatefulWidget {
  const BirthDateForm({
    super.key,
    required this.today,
    required this.saveLabel,
    required this.onSave,
    this.initial,
  });

  final DateTime today;
  final String saveLabel;
  final ValueChanged<DateTime> onSave;

  /// A data já informada, se houver
  final DateTime? initial;

  @override
  State<BirthDateForm> createState() => _BirthDateFormState();
}

class _BirthDateFormState extends State<BirthDateForm> {
  int? _day;
  int? _month;
  int? _year;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _day = initial?.day;
    _month = initial?.month;
    _year = initial?.year;
  }

  bool get _complete => _day != null && _month != null && _year != null;

  /// A data escolhida, se existe (31 de fevereiro não existe)
  DateTime? get _picked {
    if (!_complete) return null;
    final date = DateTime(_year!, _month!, _day!);
    return date.day == _day ? date : null;
  }

  bool get _inFuture {
    final picked = _picked;
    return picked != null && picked.isAfter(widget.today);
  }

  /// A data que pode ser salva: existe e não é depois de hoje
  DateTime? get _valid => _inFuture ? null : _picked;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final years = [
      for (var i = 0; i <= birthYearsBack; i++) widget.today.year - i,
    ];
    // Uma data já salva fora da lista de anos continua aparecendo
    if (_year != null && !years.contains(_year)) years.add(_year!);
    final valid = _valid;

    final String? message;
    if (valid != null) {
      message = ageSummary(valid, widget.today);
    } else if (_complete && _picked == null) {
      message = 'Essa data não existe.';
    } else if (_inFuture) {
      message = 'Essa data ainda não chegou.';
    } else {
      message = null;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              flex: 2,
              child: _Picker(
                key: const Key('birth-day'),
                label: 'Dia',
                value: _day,
                options: {for (var d = 1; d <= 31; d++) d: '$d'},
                onChanged: (v) => setState(() => _day = v),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 4,
              child: _Picker(
                key: const Key('birth-month'),
                label: 'Mês',
                value: _month,
                options: {for (var m = 1; m <= 12; m++) m: monthNames[m - 1]},
                onChanged: (v) => setState(() => _month = v),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 3,
              child: _Picker(
                key: const Key('birth-year'),
                label: 'Ano',
                value: _year,
                options: {for (final y in years) y: '$y'},
                onChanged: (v) => setState(() => _year = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 24,
          child: message == null
              ? null
              : Text(
                  message,
                  key: const Key('birth-summary'),
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: valid == null
                        ? AppColors.errorText
                        : AppColors.textPrimary,
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          key: const Key('birth-save'),
          onPressed: valid == null ? null : () => widget.onSave(valid),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSpacing.touchTarget),
          ),
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }
}

/// Uma das três listas (dia, mês, ano), com o nome em cima.
class _Picker extends StatelessWidget {
  const _Picker({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final Map<int, String> options;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.surface,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
      ),
      isEmpty: value == null,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isExpanded: true,
          items: [
            for (final entry in options.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
