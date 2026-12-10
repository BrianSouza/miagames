import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miagames/core/storage/progress_store.dart';
import 'package:miagames/core/theme/app_theme.dart';
import 'package:miagames/core/widgets/mia_avatar.dart';
import 'package:miagames/modules/game_module.dart';
import 'package:miagames/modules/game_registry.dart';
import 'package:miagames/screens/game_screen.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_narrator.dart';
import 'test_helpers.dart';

/// WebView que não abre nada: guarda os callbacks para o teste disparar
/// erro, fim de página e mensagem do jogo.
class _FakeWebViewPlatform extends WebViewPlatform {
  _FakeController? lastController;

  /// Copiado para cada controller criado. O arquivo some antes mesmo de a página começar.
  Object? loadError;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    return lastController = _FakeController(params)..loadError = loadError;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) {
    return _FakeNavigationDelegate(params);
  }

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) {
    return _FakeWebViewWidget(params);
  }
}

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params) : super.implementation();

  _FakeNavigationDelegate? delegate;
  JavaScriptChannelParams? channel;
  final List<String> loadedAssets = [];
  final List<String> scripts = [];

  /// Se não for nulo, loadFlutterAsset falha com este erro.
  Object? loadError;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {
    delegate = handler as _FakeNavigationDelegate;
  }

  @override
  Future<void> addJavaScriptChannel(
    JavaScriptChannelParams javaScriptChannelParams,
  ) async {
    channel = javaScriptChannelParams;
  }

  @override
  Future<void> loadFlutterAsset(String key) async {
    loadedAssets.add(key);
    final error = loadError;
    if (error != null) throw error;
  }

  @override
  Future<void> runJavaScript(String javaScript) async {
    scripts.add(javaScript);
  }
}

class _FakeNavigationDelegate extends PlatformNavigationDelegate {
  _FakeNavigationDelegate(super.params) : super.implementation();

  PageEventCallback? onPageStarted;
  PageEventCallback? onPageFinished;
  WebResourceErrorCallback? onWebResourceError;
  NavigationRequestCallback? onNavigationRequest;

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {
    this.onPageStarted = onPageStarted;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    this.onPageFinished = onPageFinished;
  }

  @override
  Future<void> setOnWebResourceError(
    WebResourceErrorCallback onWebResourceError,
  ) async {
    this.onWebResourceError = onWebResourceError;
  }

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback onNavigationRequest,
  ) async {
    this.onNavigationRequest = onNavigationRequest;
  }
}

class _FakeWebViewWidget extends PlatformWebViewWidget {
  _FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeWebViewPlatform platform;
  late FakeNarrator narrator;
  late ProgressStore store;

  setUp(() async {
    platform = _FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
    narrator = FakeNarrator();
    store = await memoryStore();
  });

  Future<_FakeController> openGame(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Text('casa')),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => GameScreen(
              game: findGameById('memory')!,
              difficulty: GameDifficulty.level1,
              narrator: narrator,
              store: store,
            ),
          ),
        );
    await tester.pump();
    // A transição da rota deixa a tela fora do palco no primeiro frame.
    // A Mia que pula não para, então não dá para usar pumpAndSettle.
    await tester.pump(const Duration(milliseconds: 400));
    final controller = platform.lastController;
    expect(controller, isNotNull);
    expect(controller!.delegate, isNotNull);
    return controller;
  }

  const mainFrameError = WebResourceError(
    errorCode: -1,
    description: 'net::ERR_FILE_NOT_FOUND',
    errorType: WebResourceErrorType.fileNotFound,
    isForMainFrame: true,
  );

  Future<void> showError(
    WidgetTester tester,
    _FakeController controller,
  ) async {
    controller.delegate!.onWebResourceError!(mainFrameError);
    await tester.pump();
    // a animação de entrada da Mia termina; a de carregar (que não para) já saiu
    await tester.pumpAndSettle();
  }

  testWidgets(
    'erro do documento principal mostra a Mia, fala e esconde a espera',
    (tester) async {
      final controller = await openGame(tester);
      expect(find.byType(MiaAvatar), findsOneWidget, reason: 'a Mia espera');
      expect(find.byKey(const Key('game-load-error')), findsNothing);

      await showError(tester, controller);

      expect(find.byKey(const Key('game-load-error')), findsOneWidget);
      expect(find.text('O jogo não abriu'), findsOneWidget);
      expect(find.byType(MiaAvatar), findsOneWidget);
      expect(find.byTooltip('Voltar'), findsOneWidget);
      expect(find.byTooltip('Tentar de novo'), findsOneWidget);
      expect(narrator.spoken, [gameLoadErrorSpeech]);

      // um segundo erro não fala de novo
      controller.delegate!.onWebResourceError!(mainFrameError);
      await tester.pump();
      expect(narrator.spoken, [gameLoadErrorSpeech]);
    },
  );

  testWidgets('erro de recurso que não é o documento principal é ignorado', (
    tester,
  ) async {
    final controller = await openGame(tester);
    controller.delegate!.onWebResourceError!(
      const WebResourceError(
        errorCode: 404,
        description: 'imagem',
        isForMainFrame: false,
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('game-load-error')), findsNothing);
    expect(narrator.spoken, isEmpty);

    controller.delegate!.onPageFinished!('file:///game/index.html');
    await tester.pump();

    expect(find.byType(MiaAvatar), findsNothing);
    expect(controller.scripts, hasLength(1));
    expect(controller.scripts.single, contains('"type":"INIT"'));
    expect(find.byKey(const Key('game-load-error')), findsNothing);
  });

  testWidgets('erro sem isForMainFrame conta como falha do jogo', (
    tester,
  ) async {
    final controller = await openGame(tester);
    controller.delegate!.onWebResourceError!(
      const WebResourceError(errorCode: 1, description: 'desconhecido'),
    );
    await tester.pump();

    expect(find.byKey(const Key('game-load-error')), findsOneWidget);
    expect(narrator.spoken, [gameLoadErrorSpeech]);
  });

  testWidgets('tempo esgotado mostra a tela de erro', (tester) async {
    await openGame(tester);
    await tester.pump(gameLoadTimeout);

    expect(find.byKey(const Key('game-load-error')), findsOneWidget);
    expect(narrator.spoken, [gameLoadErrorSpeech]);
  });

  testWidgets('a casinha volta para a tela de baixo', (tester) async {
    final controller = await openGame(tester);
    await showError(tester, controller);

    await tester.tap(find.byKey(const Key('game-error-back')));
    await tester.pumpAndSettle();

    expect(find.text('casa'), findsOneWidget);
    expect(find.byType(GameScreen), findsNothing);
  });

  testWidgets(
    'tentar de novo recarrega, e um carregamento que termina abre o jogo',
    (tester) async {
      final controller = await openGame(tester);
      await showError(tester, controller);
      final asset = findGameById('memory')!.assetPath;
      expect(controller.loadedAssets, [asset]);

      await tester.tap(find.byKey(const Key('game-error-retry')));
      await tester.pump();

      expect(find.byKey(const Key('game-load-error')), findsNothing);
      expect(
        find.byType(MiaAvatar),
        findsOneWidget,
        reason: 'voltou a esperar',
      );
      expect(controller.loadedAssets, [asset, asset]);

      // a página velha termina: ainda não é o jogo novo
      controller.delegate!.onPageFinished!('file:///game/index.html');
      await tester.pump();
      expect(find.byType(MiaAvatar), findsOneWidget, reason: 'ainda espera');
      expect(controller.scripts, isEmpty);

      controller.delegate!.onPageStarted!('file:///game/index.html');
      controller.delegate!.onPageFinished!('file:///game/index.html');
      await tester.pump();

      expect(find.byType(MiaAvatar), findsNothing);
      expect(controller.scripts, hasLength(1));
    },
  );

  testWidgets('arquivo do jogo que não abre mostra a tela na hora', (
    tester,
  ) async {
    platform.loadError = StateError('asset ausente');
    await openGame(tester);
    await tester.pump();

    expect(find.byKey(const Key('game-load-error')), findsOneWidget);
    expect(narrator.spoken, [gameLoadErrorSpeech]);
  });

  testWidgets('FATAL do jogo, mesmo depois de carregar, mostra a tela', (
    tester,
  ) async {
    final controller = await openGame(tester);
    controller.delegate!.onPageFinished!('file:///game/index.html');
    await tester.pump();
    expect(find.byKey(const Key('game-load-error')), findsNothing);

    controller.channel!.onMessageReceived(
      const JavaScriptMessage(message: '{"type":"FATAL","message":"script"}'),
    );
    await tester.pump();

    expect(find.byKey(const Key('game-load-error')), findsOneWidget);
    expect(narrator.spoken, [gameLoadErrorSpeech]);
  });

  testWidgets('a WebView continua só nos arquivos locais', (tester) async {
    final controller = await openGame(tester);
    final decide = controller.delegate!.onNavigationRequest!;

    expect(
      await decide(
        const NavigationRequest(url: 'https://example.com', isMainFrame: true),
      ),
      NavigationDecision.prevent,
    );
    expect(
      await decide(
        const NavigationRequest(
          url:
              'file:///android_asset/flutter_assets/assets/games/memory/index.html',
          isMainFrame: true,
        ),
      ),
      NavigationDecision.navigate,
    );
  });
}
