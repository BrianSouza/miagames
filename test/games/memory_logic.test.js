// Testes das regras do Jogo da Memória (assets/games/memory/memory-logic.js).
// Como rodar: node --test test/games/
const { test, describe } = require('node:test');
const assert = require('node:assert/strict');

const fs = require('node:fs');
const path = require('node:path');

const Logic = require('../../assets/games/memory/memory-logic.js');
const GAME_DIR = path.join(__dirname, '../../assets/games/memory');

/** Duas cartas do mesmo par, sem depender da ordem aleatória */
function findPair(state) {
  const a = state.cards[0];
  const b = state.cards.find(c => c.pairId === a.pairId && c.id !== a.id);
  return [a, b];
}

/** Duas cartas de pares diferentes */
function findMismatch(state) {
  const a = state.cards[0];
  const b = state.cards.find(c => c.pairId !== a.pairId);
  return [a, b];
}

function flipTwo(state, a, b, now = 1000) {
  return Logic.flip(Logic.flip(state, a.id, now), b.id, now);
}

describe('createGame', () => {
  Logic.LEVELS.forEach(({ pairs }, i) => {
    const level = i + 1;
    test(`nível ${level}: ${pairs} pares, todas as cartas escondidas`, () => {
      const state = Logic.createGame(level);

      assert.equal(state.level, level);
      assert.equal(state.cards.length, pairs * 2);
      assert.equal(new Set(state.cards.map(c => c.id)).size, pairs * 2);
      assert.ok(state.cards.every(c => c.state === 'hidden'));
      for (let pairId = 0; pairId < pairs; pairId++) {
        const pair = state.cards.filter(c => c.pairId === pairId);
        assert.equal(pair.length, 2);
        assert.equal(pair[0].symbol, pair[1].symbol);
        assert.ok(pair[0].name, 'cada carta tem o nome falado');
        assert.match(pair[0].label, /^(Letra [A-Z]|Número \d{1,2})$/);
      }
    });
  });

  test('o tabuleiro cresce a cada nível', () => {
    const pairs = Logic.LEVELS.map(l => l.pairs);
    assert.deepEqual(pairs, [...pairs].sort((a, b) => a - b));
    assert.equal(new Set(pairs).size, pairs.length, 'dois níveis com o mesmo número de pares');
  });

  test('letras e números juntos: cerca de 60% letras', () => {
    // [nível, letras, números]
    for (const [level, letters, numbers] of [[1, 2, 2], [2, 4, 2], [3, 5, 3], [4, 6, 4], [5, 7, 5], [6, 8, 6]]) {
      const state = Logic.createGame(level);
      const symbols = [...new Set(state.cards.map(c => c.symbol))];
      assert.equal(symbols.filter(x => /[A-Z]/.test(x)).length, letters, `nível ${level}: letras`);
      assert.equal(symbols.filter(x => /^\d+$/.test(x)).length, numbers, `nível ${level}: números`);
    }
  });

  describe('alcance dos números por nível', () => {
    const numbersIn = (level) =>
      Logic.createGame(level).cards.filter(c => c.kind === 'number').map(c => Number(c.symbol));

    test('o alcance cresce: 5, 9, 15, 20, 30 e 50', () => {
      assert.deepEqual(Logic.LEVELS.map(l => l.maxNumber), [5, 9, 15, 20, 30, 50]);
    });

    test('cada nível sorteia números até o seu máximo, e chega nele', () => {
      for (const [i, { maxNumber }] of Logic.LEVELS.entries()) {
        const seen = new Set();
        for (let n = 0; n < 4000; n++) {
          for (const x of numbersIn(i + 1)) {
            assert.ok(x >= 0 && x <= maxNumber, `nível ${i + 1} sorteou ${x}`);
            seen.add(x);
          }
        }
        assert.ok(seen.has(maxNumber), `nível ${i + 1} nunca sorteou o ${maxNumber}`);
      }
    });

    test('só a partir do nível 3 aparecem números de dois algarismos', () => {
      const seen = new Set();
      for (let n = 0; n < 2000; n++) {
        for (const level of [1, 2]) numbersIn(level).forEach(x => seen.add(x));
      }
      assert.ok([...seen].every(x => x <= 9));
      const high = new Set();
      for (let n = 0; n < 2000; n++) numbersIn(3).forEach(x => high.add(x));
      assert.ok([...high].some(x => x >= 10));
    });

    test('o número de pares de números segue a mistura de 40%', () => {
      for (const [level, numbers] of [[1, 2], [2, 2], [3, 3], [4, 4], [5, 5], [6, 6]]) {
        assert.equal(numbersIn(level).length, numbers * 2, `nível ${level}`);
      }
    });
  });

  test('não junta números com os algarismos invertidos (12 e 21)', () => {
    for (let i = 0; i < 3000; i++) {
      const numbers = [...new Set(Logic.createGame(6).cards.filter(c => c.kind === 'number').map(c => c.symbol))];
      for (const a of numbers) {
        for (const b of numbers) {
          assert.ok(!Logic.looksAlike(a, b), `${a} e ${b} juntos`);
        }
      }
    }
  });

  test('looksAlike: O/0, I/1 e algarismos invertidos', () => {
    assert.ok(Logic.looksAlike('O', '0') && Logic.looksAlike('0', 'O'));
    assert.ok(Logic.looksAlike('I', '1') && Logic.looksAlike('1', 'I'));
    assert.ok(Logic.looksAlike('12', '21') && Logic.looksAlike('31', '13'));
    assert.ok(!Logic.looksAlike('11', '11'), 'o mesmo número não é parecido com ele mesmo');
    assert.ok(!Logic.looksAlike('12', '13'));
    assert.ok(!Logic.looksAlike('A', 'B'));
  });

  test('o tipo de cada carta bate com o símbolo', () => {
    for (const card of Logic.createGame(6).cards) {
      assert.equal(card.kind, /^[A-Z]$/.test(card.symbol) ? 'letter' : 'number');
    }
  });

  test('nunca junta símbolos parecidos (O e 0, I e 1) no mesmo tabuleiro', () => {
    for (let i = 0; i < 2000; i++) {
      const symbols = new Set(Logic.createGame((i % 6) + 1).cards.map(c => c.symbol));
      for (const [a, b] of [['O', '0'], ['I', '1']]) {
        assert.ok(!(symbols.has(a) && symbols.has(b)), `${a} e ${b} juntos: ${[...symbols]}`);
      }
    }
  });

  test('a mesma partida se repete com o mesmo sorteio (seed)', () => {
    const seeded = () => { let n = 7; return () => (n = (n * 16807) % 2147483647) / 2147483647; };
    const a = Logic.createGame(3, { random: seeded() });
    const b = Logic.createGame(3, { random: seeded() });
    assert.deepEqual(a.cards, b.cards);
  });

  test('nível desconhecido cai no 1', () => {
    for (const bad of ['impossivel', 0, 7, undefined, null, NaN]) {
      assert.equal(Logic.createGame(bad).level, 1, String(bad));
      assert.equal(Logic.createGame(bad).totalPairs, 4, String(bad));
    }
  });

  test('cada partida nova recebe uma rodada nova', () => {
    const first = Logic.createGame(1);
    const second = Logic.createGame(1, { previousRound: first.round });
    assert.notEqual(first.round, second.round);
  });
});

describe('símbolos e nomes falados', () => {
  test('26 letras e 10 números, sem repetição', () => {
    assert.equal(Logic.LETTERS.length, 26);
    assert.equal(Logic.numbersUpTo(9).length, 10);
    assert.deepEqual(Logic.LETTERS.map(l => l.symbol).join(''), 'ABCDEFGHIJKLMNOPQRSTUVWXYZ');
    assert.deepEqual(Logic.numbersUpTo(9).map(n => n.symbol).join(''), '0123456789');
  });

  test('toda letra e número tem um nome falado em português', () => {
    for (const item of [...Logic.LETTERS, ...Logic.numbersUpTo(50)]) {
      assert.ok(item.name && item.name.length > 0, item.symbol);
      assert.match(item.name, /^[A-ZÁÉÍÓÚÂÊÔ][a-záéíóúâêôãõç]*( e [a-záéíóúâêôãõç]+)?$/, `nome de ${item.symbol}`);
    }
  });

  test('letras falam o NOME da letra, não o que o motor de voz leria sozinho', () => {
    const names = Object.fromEntries(Logic.LETTERS.map(l => [l.symbol, l.name]));
    assert.equal(names.B, 'Bê');
    assert.equal(names.E, 'Ê');   // sozinho, "E" seria lido como a palavra "e"
    assert.equal(names.H, 'Agá');
    assert.equal(names.W, 'Dáblio');
    assert.equal(names.Y, 'Ípsilon');
  });

  test('números falam por extenso', () => {
    assert.deepEqual(Logic.numbersUpTo(9).map(n => n.name),
      ['Zero', 'Um', 'Dois', 'Três', 'Quatro', 'Cinco', 'Seis', 'Sete', 'Oito', 'Nove']);
  });

  test('números de 10 a 50 são falados por extenso, em português do Brasil', () => {
    const expected = {
      10: 'Dez', 11: 'Onze', 12: 'Doze', 13: 'Treze', 14: 'Catorze', 15: 'Quinze',
      16: 'Dezesseis', 17: 'Dezessete', 18: 'Dezoito', 19: 'Dezenove',
      20: 'Vinte', 21: 'Vinte e um', 22: 'Vinte e dois', 29: 'Vinte e nove',
      30: 'Trinta', 33: 'Trinta e três', 37: 'Trinta e sete',
      40: 'Quarenta', 44: 'Quarenta e quatro', 45: 'Quarenta e cinco',
      50: 'Cinquenta',
    };
    for (const [n, name] of Object.entries(expected)) {
      assert.equal(Logic.numberName(Number(n)), name, `nome de ${n}`);
    }
  });

  test('findSymbol acha letras e números de qualquer tamanho', () => {
    assert.equal(Logic.findSymbol('B').name, 'Bê');
    assert.equal(Logic.findSymbol('7').name, 'Sete');
    assert.equal(Logic.findSymbol('37').name, 'Trinta e sete');
    assert.equal(Logic.findSymbol('037'), null);
    assert.equal(Logic.findSymbol('?'), null);
  });

  test('as letras e números de um jogo pequeno nunca se repetem', () => {
    for (let i = 0; i < 500; i++) {
      const symbols = Logic.pickSymbols(10).map(x => x.symbol);
      assert.equal(new Set(symbols).size, symbols.length);
    }
  });
});

describe('flip', () => {
  test('o cronômetro começa no primeiro toque, não ao criar o tabuleiro', () => {
    const state = Logic.createGame(1);
    assert.equal(state.startedAt, null);
    assert.equal(Logic.elapsedMs(state, 99_999), 0);

    const next = Logic.flip(state, state.cards[0].id, 5000);
    assert.equal(next.startedAt, 5000);
    assert.equal(Logic.elapsedMs(next, 8000), 3000);
  });

  test('a segunda carta conta uma jogada e entra em verificação', () => {
    const state = Logic.createGame(1);
    const [a, b] = findMismatch(state);

    const next = flipTwo(state, a, b);

    assert.equal(next.moves, 1);
    assert.equal(next.phase, 'checking');
    assert.deepEqual(next.flipped, [a.id, b.id]);
  });

  test('toques ignorados devolvem o mesmo estado', () => {
    const state = Logic.createGame(1);
    const [a, b] = findMismatch(state);
    const one = Logic.flip(state, a.id, 0);

    assert.equal(Logic.flip(one, a.id, 0), one, 'mesma carta duas vezes');
    assert.equal(Logic.flip(state, 999, 0), state, 'carta inexistente');

    const checking = Logic.flip(one, b.id, 0);
    const third = checking.cards.find(c => c.state === 'hidden');
    assert.equal(Logic.flip(checking, third.id, 0), checking, 'terceira carta durante a verificação');
  });

  test('não altera o estado anterior', () => {
    const state = Logic.createGame(1);
    const snapshot = JSON.stringify(state);
    Logic.flip(state, state.cards[0].id, 0);
    assert.equal(JSON.stringify(state), snapshot);
  });
});

describe('resolve', () => {
  test('par certo fica marcado como matched', () => {
    const state = Logic.createGame(1);
    const [a, b] = findPair(state);

    const { state: next, result } = Logic.resolve(flipTwo(state, a, b), state.round, 2000);

    assert.equal(result, 'match');
    assert.equal(next.matches, 1);
    assert.equal(next.phase, 'playing');
    assert.deepEqual(next.flipped, []);
    assert.ok(next.cards.filter(c => c.pairId === a.pairId).every(c => c.state === 'matched'));
  });

  test('par errado volta a ficar escondido', () => {
    const state = Logic.createGame(1);
    const [a, b] = findMismatch(state);

    const { state: next, result } = Logic.resolve(flipTwo(state, a, b), state.round, 2000);

    assert.equal(result, 'mismatch');
    assert.equal(next.matches, 0);
    assert.ok(next.cards.every(c => c.state === 'hidden'));
  });

  test('verificação agendada antes de reiniciar não afeta o jogo novo', () => {
    const old = Logic.createGame(1);
    const [a, b] = findPair(old);
    flipTwo(old, a, b); // verificação agendada com old.round

    // Reinício: o jogo novo reaproveita os mesmos ids de carta
    const fresh = Logic.createGame(1, { previousRound: old.round });
    const freshFlipped = flipTwo(fresh, ...findMismatch(fresh));

    const outcome = Logic.resolve(freshFlipped, old.round, 2000);

    assert.equal(outcome.result, null);
    assert.equal(outcome.state, freshFlipped);
  });

  test('completa o jogo no último par, com tempo desde o primeiro toque', () => {
    let state = Logic.createGame(1);
    let result;
    for (let pairId = 0; pairId < state.totalPairs; pairId++) {
      const [a, b] = state.cards.filter(c => c.pairId === pairId);
      ({ state, result } = Logic.resolve(flipTwo(state, a, b, 10_000 + pairId), state.round, 20_000));
    }

    assert.equal(result, 'complete');
    assert.equal(state.phase, 'completed');
    assert.equal(state.moves, 4); // 4 pares, 1 jogada por par
    assert.equal(Logic.elapsedMs(state, 99_999), 10_000);
    assert.equal(Logic.calcStars(state), 3);
  });
});

describe('calcStars', () => {
  test('menos jogadas = mais estrelas', () => {
    const base = Logic.createGame(1); // 4 pares: 3 estrelas até 5 jogadas, 2 até 8
    assert.equal(Logic.calcStars({ ...base, moves: 5 }), 3);
    assert.equal(Logic.calcStars({ ...base, moves: 8 }), 2);
    assert.equal(Logic.calcStars({ ...base, moves: 30 }), 1);
    assert.equal(Logic.calcStars({ ...base, moves: 0 }), 3);
  });

  test('cada nível usa a sua exigência', () => {
    for (const [i, { pairs, three, two }] of Logic.LEVELS.entries()) {
      const base = Logic.createGame(i + 1);
      assert.equal(Logic.calcStars({ ...base, moves: Math.floor(pairs / three) }), 3, `nível ${i + 1}`);
      assert.equal(Logic.calcStars({ ...base, moves: Math.floor(pairs / two) }), 2, `nível ${i + 1}`);
      assert.equal(Logic.calcStars({ ...base, moves: Math.ceil(pairs / two) + 8 }), 1, `nível ${i + 1}`);
    }
  });

  test('as razões exigidas nunca sobem: tabuleiros maiores dão mais trabalho (e sorte)', () => {
    const three = Logic.LEVELS.map(l => l.three);
    const two = Logic.LEVELS.map(l => l.two);
    assert.deepEqual(three, [...three].sort((a, b) => b - a));
    assert.deepEqual(two, [...two].sort((a, b) => b - a));
  });
});

describe('isNewRecord', () => {
  test('primeira partida (sem recorde) não é novo recorde', () => {
    assert.equal(Logic.isNewRecord(null, 3, 6), false);
  });

  test('mais estrelas vencem, mesmo com mais jogadas', () => {
    assert.equal(Logic.isNewRecord({ stars: 2, moves: 8 }, 3, 9), true);
    assert.equal(Logic.isNewRecord({ stars: 3, moves: 6 }, 2, 6), false);
  });

  test('com as mesmas estrelas, só menos jogadas é recorde', () => {
    assert.equal(Logic.isNewRecord({ stars: 2, moves: 10 }, 2, 9), true);
    assert.equal(Logic.isNewRecord({ stars: 2, moves: 10 }, 2, 10), false);
  });
});

describe('cardSize', () => {
  test('em celular retrato, a largura é o limite', () => {
    assert.equal(Logic.cardSize(340, 600, 3, 4, 10), Math.floor((340 - 20) / 3));
  });

  test('em tela baixa, a altura é o limite e o grid cabe', () => {
    const size = Logic.cardSize(800, 500, 4, 5, 10);
    assert.ok(size * 5 + 10 * 4 <= 500);
  });

  test('nunca é negativo', () => {
    assert.equal(Logic.cardSize(5, 5, 4, 5, 10), 0);
  });
});

describe('instrução falada', () => {
  test('diz o que fazer numa frase curta, sem precisar ler', () => {
    assert.match(Logic.INSTRUCTION, /cartas/);
    assert.ok(Logic.INSTRUCTION.split(' ').length <= 8, 'curta para quem tem 4 anos');
  });
});
