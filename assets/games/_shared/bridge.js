/**
 * Ponte com o Flutter, igual para todos os jogos.
 *
 *   Flutter → jogo:  window.handleFlutterMessage({type:'INIT', difficulty, gameId, sound, best})
 *   jogo → Flutter:  SPEAK {text} · GAME_COMPLETE {...} · NAVIGATE_BACK · FATAL {message}
 *
 * A voz do navegador não funciona na WebView do Android — quem fala é o Flutter.
 * FATAL avisa que o jogo quebrou ao abrir (script que não carregou, exceção ou
 * promessa rejeitada). Imagem, fonte e CSS que falham não entram: a partida segue.
 */
(function (root) {
  'use strict';

  var reportingFatal = false;

  function send(type, payload) {
    if (!root.MiaGamesFlutter) return;
    root.MiaGamesFlutter.postMessage(JSON.stringify(Object.assign({ type: type }, payload)));
  }

  /** Avisa o Flutter. O texto é só para o log; a criança vê a tela da Mia. */
  function reportFatal(message) {
    if (reportingFatal) return;
    reportingFatal = true;
    try {
      var text = String(message == null ? '' : message).slice(0, 300);
      send('FATAL', { message: text });
    } finally {
      reportingFatal = false;
    }
  }

  // capture: erro de recurso (script, imagem) não borbulha até o window
  root.addEventListener('error', function (event) {
    var target = event.target;
    if (target && target !== root && target.tagName) {
      if (String(target.tagName).toUpperCase() === 'SCRIPT') reportFatal('script');
      return;
    }
    reportFatal(event.message);
  }, true);

  root.addEventListener('unhandledrejection', function (event) {
    var reason = event.reason;
    reportFatal(reason && reason.message ? reason.message : reason);
  });

  /** Registra quem recebe o INIT (nível, som, recorde atual e a roupa da Mia) */
  function onInit(callback) {
    root.handleFlutterMessage = function (data) {
      if (!data || data.type !== 'INIT') return;
      // a Mia se veste antes de o jogo começar
      if (root.GameKit) root.GameKit.setOutfit(data.outfit);
      callback(data);
    };
  }

  root.GameBridge = {
    onInit: onInit,
    send: send,
    speak: function (text) { send('SPEAK', { text: text }); },
    complete: function (payload) { send('GAME_COMPLETE', payload); },
    back: function () { send('NAVIGATE_BACK'); },
  };
})(window);
