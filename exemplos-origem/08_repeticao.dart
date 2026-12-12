// 08_repeticao.dart
//
// Estruturas de repetição em Dart 3, processando a fila de pedidos de um
// restaurante.
//
// Executar com:  dart run 08_repeticao.dart
//
// Assim como os condicionais, os laços viram TESTES e DESVIOS no código de
// máquina: um teste decide se o corpo executa, e um salto incondicional no
// fim do corpo volta para o teste. break salta para depois do laço;
// continue salta para a próxima iteração (o teste ou a atualização).

void main() {
  secaoForClassico();
  secaoWhile();
  secaoDoWhile();
  secaoForIn();
  secaoIterator();
  secaoContinue();
  secaoBreak();
  secaoBreakRotulado();
  secaoReturn();
  secaoCollectionForIf();
}

/// Fila de pedidos do dia: uma lista constante de records nomeados.
const fila = [
  (id: 101, prato: 'Feijoada', mesa: 3, cancelado: false),
  (id: 102, prato: 'Moqueca', mesa: 5, cancelado: true),
  (id: 103, prato: 'Lasanha', mesa: 3, cancelado: false),
  (id: 104, prato: 'Risoto', mesa: 1, cancelado: false),
  (id: 105, prato: 'Salada', mesa: 2, cancelado: true),
];

// ---------------------------------------------------------------------------
// 1. for clássico: início; teste; atualização
// ---------------------------------------------------------------------------
void secaoForClassico() {
  print('=== for clássico ===');

  // for (início; teste; atualização) corpo
  //   1) início:      executa UMA vez, antes de tudo (var i = 0);
  //   2) teste:       avaliado ANTES de cada iteração; se false, sai;
  //   3) corpo:       executa;
  //   4) atualização: executa no fim de cada iteração (i++); volta ao 2.
  for (var i = 0; i < fila.length; i++) {
    print('${i + 1}º da fila: #${fila[i].id} ${fila[i].prato}');
  }
  // 1º da fila: #101 Feijoada
  // 2º da fila: #102 Moqueca
  // 3º da fila: #103 Lasanha
  // 4º da fila: #104 Risoto
  // 5º da fila: #105 Salada
  print('');
}

// ---------------------------------------------------------------------------
// 2. while: o teste vem ANTES do corpo
// ---------------------------------------------------------------------------
void secaoWhile() {
  print('=== while ===');

  // Útil quando não se sabe de antemão quantas iterações haverá: aqui,
  // repete enquanto houver pedidos pendentes.
  final pendentes = [101, 103, 104];
  while (pendentes.isNotEmpty) {
    final id = pendentes.removeAt(0);
    print('Preparando #$id (restam ${pendentes.length})');
  }
  // Preparando #101 (restam 2)
  // Preparando #103 (restam 1)
  // Preparando #104 (restam 0)

  // Como o teste é feito antes, se a condição já começa falsa o corpo
  // executa ZERO vezes.
  final filaVazia = <int>[];
  var execucoes = 0;
  while (filaVazia.isNotEmpty) {
    execucoes++;
  }
  print('while com fila vazia: $execucoes execução(ões)'); // while com fila vazia: 0 execução(ões)
  print('');
}

// ---------------------------------------------------------------------------
// 3. do-while: o corpo executa pelo menos uma vez
// ---------------------------------------------------------------------------
void secaoDoWhile() {
  print('=== do-while ===');

  // No do-while o teste fica DEPOIS do corpo. Mesmo que a condição seja
  // falsa desde o início, o corpo executa uma vez antes de ela ser testada.
  //
  // Cenário: tentar imprimir a comanda na cozinha. A impressora está
  // offline, mas a primeira tentativa sempre acontece.
  final impressoraOnline = false;
  var tentativas = 0;
  do {
    tentativas++;
    print('Enviando comanda para a cozinha (tentativa $tentativas)');
  } while (impressoraOnline && tentativas < 3);
  // Enviando comanda para a cozinha (tentativa 1)

  print('Total de tentativas: $tentativas'); // Total de tentativas: 1
  print('');
}

// ---------------------------------------------------------------------------
// 4. for-in sobre um Iterable e sobre map.entries
// ---------------------------------------------------------------------------
void secaoForIn() {
  print('=== for-in ===');

  // for-in percorre qualquer Iterable, sem índice. where devolve um
  // Iterable preguiçoso (os elementos são filtrados durante a iteração).
  for (final pedido in fila.where((p) => p.mesa == 3)) {
    print('Mesa 3 pediu: ${pedido.prato}');
  }
  // Mesa 3 pediu: Feijoada
  // Mesa 3 pediu: Lasanha

  // Map não é Iterable, mas map.entries é: um Iterable<MapEntry<K, V>>.
  final contaPorMesa = <int, double>{3: 87.5, 1: 58.9, 2: 31.0};
  for (final entrada in contaPorMesa.entries) {
    print('Mesa ${entrada.key}: R\$ ${entrada.value.toStringAsFixed(2)}');
  }
  // Mesa 3: R$ 87.50
  // Mesa 1: R$ 58.90
  // Mesa 2: R$ 31.00

  // Também é possível desestruturar o elemento direto no for-in.
  for (final (:id, :prato, mesa: _, cancelado: _) in fila.take(2)) {
    print('#$id -> $prato');
  }
  // #101 -> Feijoada
  // #102 -> Moqueca
  print('');
}

// ---------------------------------------------------------------------------
// 5. for-in é açúcar sintático sobre um Iterator
// ---------------------------------------------------------------------------
void secaoIterator() {
  print('=== for-in x Iterator ===');

  const pratos = ['Feijoada', 'Lasanha'];

  // Versão com for-in:
  for (final prato in pratos) {
    print('for-in: $prato');
  }
  // for-in: Feijoada
  // for-in: Lasanha

  // O compilador traduz o for-in acima para algo equivalente a isto:
  // pega um Iterator do Iterable, chama moveNext() para avançar (devolve
  // false quando acabou) e lê o elemento atual em current.
  final iterador = pratos.iterator;
  while (iterador.moveNext()) {
    final prato = iterador.current;
    print('iterator: $prato');
  }
  // iterator: Feijoada
  // iterator: Lasanha

  // Consequência: qualquer classe que implemente Iterable (ou seja, saiba
  // fornecer um Iterator) pode ser usada num for-in.
  print('');
}

// ---------------------------------------------------------------------------
// 6. continue: pula para a próxima iteração
// ---------------------------------------------------------------------------
void secaoContinue() {
  print('=== continue ===');

  for (final pedido in fila) {
    if (pedido.cancelado) {
      print('  (pulando #${pedido.id}: cancelado)');
      continue; // o resto do corpo é ignorado; segue para o próximo pedido
    }
    print('Servindo #${pedido.id} ${pedido.prato}');
  }
  // Servindo #101 Feijoada
  //   (pulando #102: cancelado)
  // Servindo #103 Lasanha
  // Servindo #104 Risoto
  //   (pulando #105: cancelado)
  print('');
}

// ---------------------------------------------------------------------------
// 7. break: encerra o laço
// ---------------------------------------------------------------------------
void secaoBreak() {
  print('=== break ===');

  // A cozinha só aceita 2 pedidos por vez. Ao atingir o limite, break sai do
  // laço imediatamente, sem olhar os pedidos restantes.
  const capacidade = 2;
  var aceitos = 0;
  for (final pedido in fila) {
    if (pedido.cancelado) continue;
    if (aceitos == capacidade) {
      print('Capacidade atingida; #${pedido.id} fica para depois');
      break;
    }
    aceitos++;
    print('Aceito #${pedido.id}');
  }
  // Aceito #101
  // Aceito #103
  // Capacidade atingida; #104 fica para depois
  print('');
}

// ---------------------------------------------------------------------------
// 8. break rotulado: sair de laços aninhados
// ---------------------------------------------------------------------------
void secaoBreakRotulado() {
  print('=== break rotulado ===');

  const comandas = {
    1: ['Risoto', 'Suco'],
    2: ['Salada', 'Pudim de amendoim', 'Café'],
    3: ['Feijoada', 'Caipirinha'],
  };

  // Um break comum só sai do laço MAIS INTERNO. Para encerrar os dois de uma
  // vez, rotulamos o laço externo e usamos break rotulo.
  // (Também existe continue rotulo, que pula para a próxima iteração do
  // laço rotulado.)
  busca:
  for (final MapEntry(key: mesa, value: itens) in comandas.entries) {
    for (final item in itens) {
      print('  verificando mesa $mesa: $item');
      if (item.contains('amendoim')) {
        print('Alergênico encontrado na mesa $mesa: $item');
        break busca; // sai dos DOIS laços
      }
    }
  }
  print('Busca encerrada');
  //   verificando mesa 1: Risoto
  //   verificando mesa 1: Suco
  //   verificando mesa 2: Salada
  //   verificando mesa 2: Pudim de amendoim
  // Alergênico encontrado na mesa 2: Pudim de amendoim
  // Busca encerrada
  //
  // Com um break sem rótulo, só o laço interno pararia: o externo seguiria
  // para a mesa 3 ("verificando mesa 3: Feijoada" etc.).
  print('');
}

// ---------------------------------------------------------------------------
// 9. return dentro do laço: encerra a FUNÇÃO inteira
// ---------------------------------------------------------------------------

/// Devolve o prato do pedido com o id dado, ou null se não existir.
String? localizarPedido(int id) {
  for (final pedido in fila) {
    print('  comparando #${pedido.id}');
    if (pedido.id == id) {
      return pedido.prato; // sai do laço E da função, devolvendo o valor
    }
  }
  return null; // só chega aqui se o laço terminou sem encontrar
}

void secaoReturn() {
  print('=== return no laço ===');

  print(localizarPedido(103));
  //   comparando #101
  //   comparando #102
  //   comparando #103
  // Lasanha
  // (#104 e #105 nem são comparados)
  print('');
}

// ---------------------------------------------------------------------------
// 10. collection-for e collection-if dentro de um literal de lista
// ---------------------------------------------------------------------------
void secaoCollectionForIf() {
  print('=== collection-for / collection-if ===');

  // Dentro de um literal de lista (ou Set, ou Map), for e if podem gerar
  // elementos. Não são comandos: são "elementos de coleção" que o compilador
  // expande enquanto constrói a lista.
  final diaMovimentado = fila.length > 4;

  final painelDaCozinha = [
    'Couvert',
    for (final pedido in fila)
      if (!pedido.cancelado) pedido.prato,
    if (diaMovimentado) 'Chamar ajudante' else 'Equipe normal',
  ];
  print(painelDaCozinha);
  // [Couvert, Feijoada, Lasanha, Risoto, Chamar ajudante]

  // Transformando os elementos no caminho:
  final etiquetas = [
    for (final pedido in fila)
      if (!pedido.cancelado) '#${pedido.id}/mesa ${pedido.mesa}',
  ];
  print(etiquetas); // [#101/mesa 3, #103/mesa 3, #104/mesa 1]

  // Funciona também em Map: pedidos ativos indexados por id.
  final ativosPorId = {
    for (final pedido in fila)
      if (!pedido.cancelado) pedido.id: pedido.prato,
  };
  print(ativosPorId); // {101: Feijoada, 103: Lasanha, 104: Risoto}
}
