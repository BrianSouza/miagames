// A ponte avisa o Flutter só quando o jogo quebra de verdade.
// Imagem, fonte e CSS que falham não derrubam a partida.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function loadBridge() {
  const messages = [];
  const listeners = {};
  const window = {
    addEventListener(type, fn) {
      (listeners[type] ??= []).push(fn);
    },
    MiaGamesFlutter: {
      postMessage(raw) {
        messages.push(JSON.parse(raw));
      },
    },
  };
  const context = { window };
  vm.runInNewContext(
    fs.readFileSync(
      path.join(__dirname, '../../assets/games/_shared/bridge.js'),
      'utf8',
    ),
    context,
  );
  return { messages, listeners, window, bridge: context.window.GameBridge };
}

function fatalMessages(messages) {
  return messages.filter((m) => m.type === 'FATAL');
}

test('imagem e CSS que falham não viram FATAL', () => {
  const { messages, listeners } = loadBridge();
  const onError = listeners.error[0];
  onError({ target: { tagName: 'IMG' }, message: 'foto' });
  onError({ target: { tagName: 'LINK' }, message: 'fonte' });
  assert.deepEqual(fatalMessages(messages), []);
});

test('script que não carrega, exceção e promessa rejeitada viram FATAL', () => {
  const { messages, listeners } = loadBridge();
  const onError = listeners.error[0];
  onError({ target: { tagName: 'script' }, message: '404' });
  onError({ target: listeners, message: 'estourou' });
  listeners.unhandledrejection[0]({ reason: new Error('promessa') });
  listeners.unhandledrejection[0]({ reason: 'texto' });

  assert.deepEqual(
    fatalMessages(messages).map((m) => m.message),
    ['script', 'estourou', 'promessa', 'texto'],
  );
});

test('erro de script no window (sem tagName) também avisa', () => {
  const { messages, listeners, window } = loadBridge();
  listeners.error[0]({ target: window, message: 'ReferenceError: x' });
  assert.deepEqual(fatalMessages(messages).map((m) => m.message), [
    'ReferenceError: x',
  ]);
});

test('as outras mensagens da ponte continuam iguais', () => {
  const { messages, bridge } = loadBridge();
  bridge.speak('Oi');
  bridge.back();
  bridge.complete({ stars: 3, moves: 1, timeSeconds: 4 });
  assert.deepEqual(messages, [
    { type: 'SPEAK', text: 'Oi' },
    { type: 'NAVIGATE_BACK' },
    { type: 'GAME_COMPLETE', stars: 3, moves: 1, timeSeconds: 4 },
  ]);
});
