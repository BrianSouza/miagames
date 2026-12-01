import 'package:flutter/material.dart';
import 'core/audio/narrator.dart';
import 'core/storage/progress_store.dart';
import 'core/theme/app_theme.dart';
import 'screens/birth_date_screen.dart';
import 'screens/home_screen.dart';

class MiaGamesApp extends StatelessWidget {
  const MiaGamesApp({
    super.key,
    required this.narrator,
    required this.store,
    this.gameBuilder,
  });

  /// Injetados para que os testes usem um narrador falso (sem motor de voz)
  /// e um armazenamento em memória.
  final Narrator narrator;
  final ProgressStore store;

  /// Só para testes: troca a tela do jogo (a WebView não roda neles)
  final GameScreenBuilder? gameBuilder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiaGames',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // Na primeira abertura, os pais informam a data de nascimento (ou pulam);
      // depois, sempre a Home
      home: ListenableBuilder(
        listenable: store,
        builder: (context, _) => store.childAsked
            ? HomeScreen(
                narrator: narrator,
                store: store,
                gameBuilder: gameBuilder,
              )
            : BirthDateScreen(store: store),
      ),
    );
  }
}
