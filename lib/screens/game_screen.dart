import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/audio/narrator.dart';
import '../core/bridge/game_session.dart';
import '../core/storage/progress_store.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/widgets/exit_guard.dart';
import '../core/widgets/mia_avatar.dart';
import '../modules/game_module.dart';
import '../modules/outfit_progress.dart';
import '../modules/outfits.dart';

/// Quanto a Mia espera o jogo local abrir. Passou disso, ela pede para voltar.
///
/// O HTML é do próprio app, então alguns segundos bastariam; a primeira
/// WebView num aparelho lento pode demorar mais. A tela de espera continua
/// sendo a Mia pulando, não um círculo mudo.
const gameLoadTimeout = Duration(seconds: 20);

/// O que a voz fala quando o jogo não abre. Sem o motivo técnico: quem tem
/// 5 anos só precisa achar a casinha.
const gameLoadErrorSpeech = 'O jogo não abriu. Toque na casinha para voltar.';

/// Carrega um mini-jogo (HTML/JS em assets/) numa WebView e faz a ponte
/// entre ele e o Flutter: configuração inicial, voz, navegação e progresso.
///
/// Se o arquivo principal não abre, o tempo estoura ou o jogo avisa que
/// quebrou (`FATAL`), a criança vê a Mia em vez de uma tela em branco.
class GameScreen extends StatefulWidget {
  final GameModule game;
  final GameDifficulty difficulty;
  final Narrator narrator;
  final ProgressStore store;

  const GameScreen({
    super.key,
    required this.game,
    required this.difficulty,
    required this.narrator,
    required this.store,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final WebViewController _controller;
  late final GameSession _session;
  Timer? _loadTimer;
  int _attempt = 0;

  /// O fim da página anterior não pode contar como o jogo novo. O primeiro
  /// carregamento aceita o fim mesmo sem "started"; depois de tentar de novo,
  /// só vale o fim de uma página que começou de novo.
  bool _acceptFinish = true;
  bool _isLoading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _session = GameSession(
      game: widget.game,
      difficulty: widget.difficulty,
      narrator: widget.narrator,
      store: widget.store,
      // Navigator.pop não passa pelo ExitGuard: o jogo já exigiu segurar o botão
      onNavigateBack: () {
        if (mounted) Navigator.pop(context);
      },
      onFatal: (message) => _showLoadError('erro do jogo: $message'),
    );
    _buildController();
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    widget.narrator.stop();
    super.dispose();
  }

  void _buildController() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.background)
      ..setNavigationDelegate(
        NavigationDelegate(
          // O jogo é local: nenhuma navegação para fora dos assets do app
          onNavigationRequest: (request) =>
              Uri.tryParse(request.url)?.scheme == 'file'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageStarted: (_) {
            _acceptFinish = true;
          },
          onPageFinished: (_) {
            // Uma página de erro também "termina". Não esconder a Mia por isso,
            // nem tratar o fim da página velha como o jogo que acabou de reabrir.
            if (!_acceptFinish || _loadFailed || !mounted) return;
            _acceptFinish = false;
            _loadTimer?.cancel();
            _sendInitConfig();
            setState(() => _isLoading = false);
          },
          onWebResourceError: (error) {
            // Imagem, fonte ou CSS: o jogo segue. Só o documento principal
            // deixa a tela em branco se falhar. isForMainFrame nulo conta
            // como principal: engolir isso esconderia a falha.
            if (error.isForMainFrame == false) return;
            _showLoadError(
              'recurso principal (${error.errorType ?? error.errorCode}): '
              '${error.description}',
            );
          },
        ),
      )
      ..addJavaScriptChannel(
        'MiaGamesFlutter',
        onMessageReceived: (message) => _session.handle(message.message),
      );
    _loadGame();
  }

  void _loadGame() {
    final attempt = ++_attempt;
    _loadTimer?.cancel();
    _loadTimer = Timer(gameLoadTimeout, () {
      if (attempt != _attempt) return;
      _showLoadError('o jogo não abriu a tempo');
    });
    _controller
        .loadFlutterAsset(widget.game.assetPath)
        .then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            if (attempt != _attempt) return;
            _showLoadError('não foi possível abrir o arquivo do jogo: $error');
          },
        );
  }

  void _showLoadError(String reason) {
    _loadTimer?.cancel();
    if (!mounted || _loadFailed) return;
    debugPrint('GameScreen: $reason');
    setState(() {
      _loadFailed = true;
      _isLoading = false;
    });
    widget.narrator.speak(gameLoadErrorSpeech);
  }

  void _retry() {
    _acceptFinish = false;
    setState(() {
      _loadFailed = false;
      _isLoading = true;
    });
    _loadGame();
  }

  void _sendInitConfig() {
    final config = jsonEncode(_session.initMessage());
    _controller.runJavaScript('window.handleFlutterMessage($config)');
  }

  @override
  Widget build(BuildContext context) {
    return ExitGuard(
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_loadFailed)
                _GameLoadError(
                  key: const Key('game-load-error'),
                  outfits: wornOutfits(widget.store),
                  onBack: () => Navigator.pop(context),
                  onRetry: _retry,
                )
              else if (_isLoading)
                _MiaLoading(outfits: wornOutfits(widget.store)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Enquanto o jogo carrega, a Mia "pensa" dando pulinhos (no lugar do círculo
/// girando, que não diz nada para quem tem 5 anos).
class _MiaLoading extends StatefulWidget {
  const _MiaLoading({required this.outfits});

  final List<Outfit> outfits;

  @override
  State<_MiaLoading> createState() => _MiaLoadingState();
}

class _MiaLoadingState extends State<_MiaLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      alignment: Alignment.center,
      child: AnimatedBuilder(
        animation: _bounce,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -16 * Curves.easeInOut.transform(_bounce.value)),
          child: child,
        ),
        child: MiaAvatar(
          pose: MiaPose.think,
          size: 160,
          outfits: widget.outfits,
        ),
      ),
    );
  }
}

/// O jogo não abriu. A Mia fica parada (no carregamento ela pula) e dois
/// botões grandes: tentar de novo, ou voltar para a casa. Um toque basta;
/// a criança já está presa, não precisa segurar.
class _GameLoadError extends StatelessWidget {
  const _GameLoadError({
    super.key,
    required this.outfits,
    required this.onBack,
    required this.onRetry,
  });

  final List<Outfit> outfits;
  final VoidCallback onBack;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final miaSize = constraints.maxHeight < 480 ? 112.0 : 168.0;
          return Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Column(
              children: [
                const Spacer(),
                MiaPopIn(
                  child: MiaAvatar(
                    pose: MiaPose.think,
                    size: miaSize,
                    outfits: outfits,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'O jogo não abriu',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _RoundButton(
                      key: const Key('game-error-retry'),
                      tooltip: 'Tentar de novo',
                      icon: Icons.refresh_rounded,
                      onPressed: onRetry,
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    _RoundButton(
                      key: const Key('game-error-back'),
                      tooltip: 'Voltar',
                      icon: Icons.home_rounded,
                      onPressed: onBack,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 96,
        height: 96,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            shape: const CircleBorder(),
            backgroundColor: const Color(0xFF0B7A73),
            foregroundColor: Colors.white,
            padding: EdgeInsets.zero,
          ),
          child: Icon(icon, size: 52),
        ),
      ),
    );
  }
}
