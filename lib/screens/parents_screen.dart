import 'package:flutter/material.dart';

import '../core/audio/narrator.dart';
import '../core/storage/progress_store.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/widgets/star_rating.dart';
import '../modules/game_module.dart';
import '../modules/furniture.dart';
import '../modules/game_registry.dart';
import '../modules/outfit_progress.dart';
import 'birth_date_screen.dart';

/// Área dos pais: data de nascimento da criança (que escolhe a faixa de
/// idade), liga/desliga voz e sons, avisa se falta a voz em português, mostra o
/// progresso e permite apagá-lo. Só é aberta depois do
/// bloqueio parental.
class ParentsScreen extends StatelessWidget {
  const ParentsScreen({super.key, required this.store, required this.narrator});

  final ProgressStore store;
  final Narrator narrator;

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar progresso?'),
        content: const Text(
          'Os recordes e as estrelas de todos os jogos serão apagados. '
          'Isso não pode ser desfeito.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await store.clearProgress();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Progresso apagado')));
  }

  /// Informar, mudar ou remover a data de nascimento.
  Future<void> _editBirthDate(BuildContext context) async {
    final current = store.birthDate;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Data de nascimento'),
        content: SizedBox(
          width: 420,
          child: BirthDateForm(
            today: store.today,
            initial: current,
            saveLabel: 'Salvar',
            onSave: (date) {
              store.setBirthDate(date);
              Navigator.pop(ctx);
            },
          ),
        ),
        actions: [
          if (current != null)
            TextButton(
              key: const Key('birth-remove'),
              onPressed: () {
                store.setBirthDate(null);
                Navigator.pop(ctx);
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
              child: const Text('Remover data'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Área dos pais')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          // Lida a cada mudança do store: muda na hora ao salvar ou remover a data
          final birthDate = store.birthDate;
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            children: [
              _SectionTitle('Criança'),
              ListTile(
                key: const Key('birth-date-tile'),
                title: const Text('Data de nascimento'),
                subtitle: Text(
                  birthDate == null
                      ? 'Não informada: todos os jogos começam no nível 1'
                      : '${formatDate(birthDate)} · '
                            '${ageSummary(birthDate, store.today)}',
                ),
                trailing: TextButton(
                  key: const Key('birth-edit'),
                  onPressed: () => _editBirthDate(context),
                  child: Text(birthDate == null ? 'Informar' : 'Mudar'),
                ),
              ),
              const Divider(height: AppSpacing.xl),
              _SectionTitle('Som'),
              FutureBuilder<VoiceSupport>(
                future: narrator.checkVoice(),
                builder: (context, snapshot) {
                  final support = snapshot.data;
                  if (support == null || !support.needsAttention) {
                    return const SizedBox.shrink();
                  }
                  return _VoiceWarning(support: support);
                },
              ),
              SwitchListTile(
                title: const Text('Voz'),
                subtitle: const Text(
                  'Fala o nome dos jogos, das cartas e comemora os acertos',
                ),
                value: store.voiceEnabled,
                onChanged: store.setVoiceEnabled,
              ),
              SwitchListTile(
                title: const Text('Efeitos sonoros'),
                subtitle: const Text('Sons ao virar cartas, acertar e vencer'),
                value: store.soundEnabled,
                onChanged: store.setSoundEnabled,
              ),
              const Divider(height: AppSpacing.xl),
              _SectionTitle('Progresso'),
              for (final game in gameRegistry.where((g) => !g.freePlay)) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    0,
                  ),
                  child: Text(
                    game.displayName,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                for (final diff in game.difficulties)
                  _RecordTile(
                    game: game,
                    difficulty: diff,
                    record: store.record(game.id, diff),
                  ),
              ],
              // O quarto da Mia não tem níveis nem recorde: aqui só aparece quanto já abriu
              for (final game in gameRegistry.where((g) => g.freePlay))
                ListTile(
                  title: Text(
                    game.displayName,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${unlockedFurniture(totalStars(store)).length} de ${furniture.length} móveis abertos',
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: OutlinedButton.icon(
                  onPressed: () => _confirmClear(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorText,
                    minimumSize: const Size.fromHeight(AppSpacing.touchTarget),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Apagar progresso'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Aviso de que falta a voz em português do Brasil, com o caminho para
/// instalar.
class _VoiceWarning extends StatelessWidget {
  const _VoiceWarning({required this.support});

  final VoiceSupport support;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final missing = support == VoiceSupport.missing;
    return Card(
      key: const Key('voice-warning'),
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      color: const Color(0xFFFFF4D6),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.record_voice_over_rounded),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    missing
                        ? 'Falta a voz em português'
                        : 'Falta a voz do Brasil',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              missing ? _voiceMissingText : _voicePortugalText,
              style: text.bodyMedium?.copyWith(color: AppColors.textPrimary),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              voiceInstallTip,
              style: text.bodyMedium?.copyWith(color: AppColors.textSecond),
            ),
          ],
        ),
      ),
    );
  }
}

const _voiceMissingText =
    'Este aparelho não tem voz em português instalada. Sem ela, quem ainda '
    'não lê não ouve as instruções dos jogos.';

const _voicePortugalText =
    'Este aparelho não tem a voz em português do Brasil, então o app está '
    'falando com a voz de Portugal.';

/// Como instalar a voz pt-BR (o caminho muda um pouco de aparelho para
/// aparelho).
const voiceInstallTip =
    'Para instalar: no Android, abra as Configurações, procure '
    '"Conversão de texto em voz" (ou "Texto para fala") e baixe os dados de '
    'voz em Português (Brasil). No iPhone ou iPad, vá em Ajustes > '
    'Acessibilidade > Conteúdo Falado > Vozes > Português (Brasil). Depois, '
    'feche e abra o app de novo.';

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: AppColors.textSecond,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.game,
    required this.difficulty,
    required this.record,
  });

  final GameModule game;
  final GameDifficulty difficulty;
  final GameRecord? record;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final hint = game.hintFor(difficulty);
    return ListTile(
      // O que o nível traz (ex.: "Contar de 1 a 10"), que a criança não lê
      title: Text(
        hint.isEmpty ? difficulty.label : '${difficulty.label} · $hint',
      ),
      subtitle: Text(
        r == null
            ? 'Ainda não jogou'
            : 'Recorde: ${game.scoreText(r.moves)} · '
                  '${r.timesPlayed} ${r.timesPlayed == 1 ? 'partida' : 'partidas'}',
      ),
      trailing: r == null ? null : StarRating(stars: r.stars),
    );
  }
}
