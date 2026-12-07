import 'package:flutter/material.dart';
import '../core/audio/narrator.dart';
import '../core/storage/progress_store.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/widgets/game_tile.dart';
import '../core/widgets/level_unlocked_dialog.dart';
import '../core/widgets/mia_avatar.dart';
import '../core/widgets/parental_gate.dart';
import '../modules/furniture.dart';
import '../modules/game_module.dart';
import '../modules/game_registry.dart';
import '../modules/level_progress.dart';
import '../modules/outfit_progress.dart';
import '../modules/outfits.dart';
import 'level_sheet.dart';
import 'wardrobe_screen.dart';
import 'game_screen.dart';
import 'parents_screen.dart';

/// O que a Mia diz quando a criança toca nela
const miaGreeting = 'Oi! Vamos brincar?';

/// Tela inicial: a Mia acena e os jogos do [gameRegistry] são cartões grandes,
/// na ordem da faixa de idade da criança (veja [gamesForHome]).
/// Nomes de jogos e dificuldades são falados ao toque, para quem ainda não
/// sabe ler.
/// Como abrir a tela de um jogo. Os testes trocam por uma tela falsa (a WebView
/// não roda neles).
typedef GameScreenBuilder =
    Widget Function(
      BuildContext context,
      GameModule game,
      GameDifficulty difficulty,
    );

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.narrator,
    required this.store,
    this.gameBuilder,
  });

  final Narrator narrator;
  final ProgressStore store;
  final GameScreenBuilder? gameBuilder;

  /// A Área dos pais fica atrás de uma pergunta que crianças de até 7 anos
  /// não conseguem responder (e que trava depois de 3 erros seguidos).
  Future<void> _openParentsArea(BuildContext context) async {
    final allowed = await showParentalGate(context, store: store);
    if (!allowed || !context.mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ParentsScreen(store: store, narrator: narrator),
      ),
    );
  }

  Future<void> _openWardrobe(BuildContext context) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => WardrobeScreen(narrator: narrator, store: store),
    ),
  );

  /// Abre o jogo no nível escolhido. Ao voltar, se um nível novo abriu, a Mia comemora
  /// e a criança pode seguir direto para ele.
  Future<void> _openGame(
    BuildContext context,
    GameModule game,
    GameDifficulty difficulty,
  ) async {
    final before = unlockedLevels(store, game).toSet();
    final outfitsBefore = unlockedOutfits(totalStars(store)).length;
    final furnitureBefore = unlockedFurniture(totalStars(store)).length;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (ctx) =>
            gameBuilder?.call(ctx, game, difficulty) ??
            GameScreen(
              game: game,
              difficulty: difficulty,
              narrator: narrator,
              store: store,
            ),
      ),
    );
    if (!context.mounted) return;

    // Um nível novo abriu? A Mia comemora e a criança pode seguir direto para ele.
    // (Compara os conjuntos, e não a contagem: se a idade mudou, os níveis abertos
    // podem ter um buraco, e o novo nem sempre é o de número igual à contagem.)
    final newLevels = unlockedLevels(
      store,
      game,
    ).where((d) => !before.contains(d));
    if (newLevels.isNotEmpty) {
      final opened = newLevels.last;
      narrator.speak(levelUnlockedSpeech(opened));
      final playNow = await showLevelUnlockedDialog(
        context,
        difficulty: opened,
        outfits: wornOutfits(store),
      );
      if (playNow && context.mounted) {
        narrator.speak(opened.spoken);
        await _openGame(context, game, opened);
        return; // o jogo seguinte cuida dos acessórios que ganhar
      }
    }

    // As estrelas somadas abriram um acessório? A Mia o ganha e a criança pode vestir.
    final earned = unlockedOutfits(totalStars(store)).skip(outfitsBefore);
    for (final outfit in earned) {
      if (!context.mounted) return;
      narrator.speak(outfitUnlockedSpeech(outfit));
      final wearNow = await showOutfitUnlockedDialog(
        context,
        outfit: outfit,
        worn: wornOutfits(store),
      );
      if (wearNow) {
        await store.setWornOutfitIds(wear(store.wornOutfitIds, outfit));
      }
    }

    // As estrelas abriram um móvel para o quarto da Mia? A criança pode ir vê-lo na hora.
    final room = findGameById('mia-room');
    final newFurniture = unlockedFurniture(
      totalStars(store),
    ).skip(furnitureBefore);
    for (final item in newFurniture) {
      if (!context.mounted || room == null || game.freePlay) return;
      narrator.speak(furnitureUnlockedSpeech(item));
      final seeNow = await showFurnitureUnlockedDialog(context, item: item);
      if (seeNow && context.mounted) {
        await _openGame(context, room, GameDifficulty.level1);
        return; // os outros móveis novos já estão na bandeja do quarto
      }
    }
  }

  /// Um jogo com níveis abre a trilha; um jogo livre (o quarto da Mia) abre direto.
  void _onGameTap(BuildContext context, GameModule game) {
    if (!game.freePlay) return _showLevelPicker(context, game);
    narrator.speak(game.displayName);
    _openGame(context, game, GameDifficulty.level1);
  }

  void _showLevelPicker(BuildContext context, GameModule game) {
    narrator.speak(game.displayName);
    showModalBottomSheet<void>(
      context: context,
      // Deixa a folha usar a altura que precisar (e rolar) em telas baixas
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      builder: (ctx) => LevelSheet(
        game: game,
        store: store,
        outfits: wornOutfits(store),
        onLocked: (diff) => narrator.speak(
          'Ganhe duas estrelas no ${diff.previous!.spoken.toLowerCase()} para abrir este.',
        ),
        onSelect: (diff) {
          narrator.speak(diff.spoken);
          Navigator.pop(ctx);
          _openGame(context, game, diff);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      // A Mia da Home se atualiza quando o guarda-roupa muda (a Home fica atrás dele)
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) {
              // Celular e tablet em pé: 2 colunas; telas largas (paisagem): 4
              final columns = box.maxWidth >= 840 ? 4 : 2;
              final narrow = box.maxWidth < 400;
              // Com a idade informada, os jogos da faixa vêm primeiro
              final games = gamesForHome(store.ageGroup);
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _Header(
                      narrow: narrow,
                      voiceSupport: narrator.checkVoice(),
                      outfits: wornOutfits(store),
                      onGreeting: () => narrator.speak(miaGreeting),
                      onWardrobe: () => _openWardrobe(context),
                      onParentsArea: () => _openParentsArea(context),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.xl,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: AppSpacing.md,
                        mainAxisSpacing: AppSpacing.lg,
                        childAspectRatio: narrow ? 0.78 : 0.85,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) => GameTile(
                          game: games[i],
                          onTap: () => _onGameTap(context, games[i]),
                        ),
                        childCount: games.length,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.narrow,
    required this.voiceSupport,
    required this.outfits,
    required this.onGreeting,
    required this.onWardrobe,
    required this.onParentsArea,
  });

  final bool narrow;

  /// Se falta a voz em português, a engrenagem ganha um ponto para os pais
  final Future<VoiceSupport> voiceSupport;
  final List<Outfit> outfits;
  final VoidCallback onGreeting;
  final VoidCallback onWardrobe;
  final VoidCallback onParentsArea;

  @override
  Widget build(BuildContext context) {
    final wardrobeButton = IconButton.filledTonal(
      onPressed: onWardrobe,
      tooltip: 'Vestir a Mia',
      iconSize: 30,
      constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
      icon: const Icon(Icons.checkroom_rounded),
    );
    final parentsButton = IconButton(
      onPressed: onParentsArea,
      tooltip: 'Área dos pais',
      iconSize: 26,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      color: AppColors.textSecond,
      icon: FutureBuilder<VoiceSupport>(
        future: voiceSupport,
        builder: (context, snapshot) => Badge(
          key: const Key('parents-badge'),
          isLabelVisible: snapshot.data?.needsAttention ?? false,
          child: const Icon(Icons.settings_rounded),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          GestureDetector(
            onTap: onGreeting,
            child: MiaPopIn(
              child: MiaAvatar(
                pose: MiaPose.wave,
                size: narrow ? 96 : 128,
                outfits: outfits,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _SpeechBubble(onTap: onGreeting, compact: narrow),
            ),
          ),
          // Os botões: o guarda-roupa é da criança (grande e alegre); a engrenagem é discreta e longe do
          // dedo dela, e o bloqueio parental protege. Em tela estreita ficam um sobre o outro,
          // para sobrar espaço para o balão da Mia.
          if (narrow)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [wardrobeButton, parentsButton],
            )
          else ...[
            wardrobeButton,
            Align(alignment: Alignment.topRight, child: parentsButton),
          ],
        ],
      ),
    );
  }
}

/// Balão de fala da Mia. Tocar nele repete a saudação em voz alta.
class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({required this.onTap, required this.compact});

  final VoidCallback onTap;

  /// Tela estreita: sem o alto-falante e com letra menor, para a frase caber
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: miaGreeting,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            CustomPaint(
              size: const Size(12, 20),
              painter: _BubbleTailPainter(),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A000000), offset: Offset(0, 3)),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        miaGreeting,
                        style:
                            (compact
                                    ? Theme.of(context).textTheme.titleMedium
                                    : Theme.of(context).textTheme.titleLarge)
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(
                        Icons.volume_up_rounded,
                        color: AppColors.textSecond,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width, 0)
      ..lineTo(0, size.height / 2)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
