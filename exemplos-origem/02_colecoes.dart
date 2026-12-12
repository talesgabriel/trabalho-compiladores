// 02_colecoes.dart
//
// Coleções e estruturas de dados de Dart 3, modelando o estoque de uma
// pequena loja de papelaria.
//
// Executar com:  dart run 02_colecoes.dart
//
// dart:typed_data faz parte do SDK (biblioteca do núcleo), não é um pacote
// externo.

import 'dart:typed_data';

void main() {
  secaoListaFixa();
  secaoListaExpansivel();
  secaoSet();
  secaoMap();
  secaoRecord();
  secaoEnum();
  secaoTypedData();
}

// ---------------------------------------------------------------------------
// 1. List de tamanho fixo: List.filled
// ---------------------------------------------------------------------------
void secaoListaFixa() {
  print('=== List de tamanho fixo ===');

  // List.filled(n, valor) cria uma lista com n posições, todas com o mesmo
  // valor inicial. Por padrão (growable: false) o tamanho é FIXO: na VM ela é
  // um bloco contíguo de n referências, alocado de uma vez, sem espaço extra.
  // O acesso por índice é O(1): endereço base + índice * tamanho da referência.
  //
  // Cenário: a loja tem exatamente 3 prateleiras; guardamos quantos itens há
  // em cada uma.
  final List<int> prateleiras = List.filled(3, 0);
  print(prateleiras); // [0, 0, 0]

  // Trocar o valor de uma posição é permitido (a lista não é imutável)...
  prateleiras[1] = 12;
  print(prateleiras); // [0, 12, 0]

  // ...mas mudar o TAMANHO não é: add, remove, clear etc. lançam
  // UnsupportedError em tempo de execução. O tipo estático continua sendo
  // List<int>, então o compilador não tem como barrar a chamada.
  try {
    prateleiras.add(7);
  } on UnsupportedError catch (e) {
    print('UnsupportedError: ${e.message}');
    // UnsupportedError: Cannot add to a fixed-length list
  }
  print(prateleiras.length); // 3

  // Cuidado: List.filled repete a MESMA referência em todas as posições.
  // Com int não importa (int é imutável), mas List.filled(3, <int>[]) faria
  // as 3 posições apontarem para uma única lista. Para objetos mutáveis,
  // use List.generate(3, (_) => <int>[]).
  print('');
}

// ---------------------------------------------------------------------------
// 2. List expansível: literal tipado <int>[]
// ---------------------------------------------------------------------------
void secaoListaExpansivel() {
  print('=== List expansível ===');

  // O literal <int>[] cria uma lista vazia e expansível (growable). Por baixo,
  // ela guarda um array interno com capacidade maior que o tamanho atual;
  // quando enche, aloca um array maior (crescimento geométrico) e copia os
  // elementos. Assim, add no final custa O(1) amortizado.
  //
  // O <int> fixa o tipo dos elementos: vendasDoDia.add('x') não compila.
  //
  // Cenário: quantidade de itens em cada venda feita hoje.
  final vendasDoDia = <int>[];
  vendasDoDia.add(3);
  vendasDoDia.addAll([5, 2]);
  print(vendasDoDia); // [3, 5, 2]

  // insert no início desloca todos os elementos uma posição: O(n).
  vendasDoDia.insert(0, 1);
  print(vendasDoDia); // [1, 3, 5, 2]

  // removeLast só diminui o tamanho: O(1).
  print(vendasDoDia.removeLast()); // 2
  print(vendasDoDia); // [1, 3, 5]
  print(vendasDoDia.length); // 3

  final totalItens = vendasDoDia.fold(0, (soma, qtd) => soma + qtd);
  print('Itens vendidos hoje: $totalItens'); // Itens vendidos hoje: 9
  print('');
}

// ---------------------------------------------------------------------------
// 3. Set: elementos únicos
// ---------------------------------------------------------------------------
void secaoSet() {
  print('=== Set ===');

  // Um Set não aceita duplicatas. A implementação padrão (LinkedHashSet) é
  // uma tabela hash: cada elemento é posicionado pelo seu hashCode e comparado
  // com ==. Por isso contains e add custam O(1) em média, contra O(n) de uma
  // busca em List. O "Linked" significa que a ordem de inserção é mantida.
  //
  // Cenário: o leitor de código de barras registrou alguns produtos repetidos;
  // queremos saber quais códigos distintos passaram pelo caixa.
  const codigosLidos = [101, 205, 101, 330, 205, 101];
  final codigosUnicos = codigosLidos.toSet();

  print(codigosUnicos); // {101, 205, 330}
  print(codigosUnicos.length); // 3
  print(codigosUnicos.contains(330)); // true

  // add devolve false quando o elemento já existia (nada muda).
  print(codigosUnicos.add(101)); // false
  print(codigosUnicos.add(412)); // true
  print(codigosUnicos); // {101, 205, 330, 412}

  // Literal de Set: chaves com elementos. (Atenção: {} sozinho é um Map vazio;
  // um Set vazio se escreve <int>{}.)
  final promocao = <int>{205, 412, 999};
  print(codigosUnicos.intersection(promocao)); // {205, 412}
  print('');
}

// ---------------------------------------------------------------------------
// 4. Map<String, int>: produto -> quantidade
// ---------------------------------------------------------------------------
void secaoMap() {
  print('=== Map ===');

  // Um Map associa chaves a valores. O padrão (LinkedHashMap) também é uma
  // tabela hash indexada pela chave: buscar estoque['caneta'] calcula o hash
  // de 'caneta' e vai direto ao balde certo, em O(1) médio. A ordem de
  // iteração é a ordem de inserção.
  final estoque = <String, int>{
    'caneta': 40,
    'caderno': 15,
    'borracha': 0,
  };

  // Inserir/atualizar pela chave.
  estoque['lapis'] = 25;
  estoque.update('caderno', (qtd) => qtd - 3); // vendemos 3 cadernos

  // O operador [] devolve int? (pode ser null), porque a chave pode não
  // existir. O null safety obriga a tratar esse caso.
  print(estoque['caneta']); // 40
  print(estoque['regua']); // null
  print(estoque['regua'] ?? 0); // 0
  print(estoque.containsKey('lapis')); // true

  // Iterando por .entries: cada item é um MapEntry<String, int>, com .key e
  // .value.
  for (final entrada in estoque.entries) {
    print('${entrada.key}: ${entrada.value}');
  }
  // caneta: 40
  // caderno: 12
  // borracha: 0
  // lapis: 25

  // Em Dart 3 dá para desestruturar o MapEntry com um padrão de objeto.
  for (final MapEntry(key: produto, value: qtd) in estoque.entries) {
    if (qtd == 0) {
      print('Repor: $produto'); // Repor: borracha
    }
  }

  final totalUnidades = estoque.values.fold(0, (soma, qtd) => soma + qtd);
  print('Unidades em estoque: $totalUnidades'); // Unidades em estoque: 77
  print('');
}

// ---------------------------------------------------------------------------
// 5. Record nomeado: ({String nome, double preco})
// ---------------------------------------------------------------------------

/// Busca um produto pelo código e devolve DOIS valores de uma vez, sem
/// precisar criar uma classe só para isso.
({String nome, double preco}) buscarProduto(int codigo) {
  return switch (codigo) {
    101 => (nome: 'Caneta', preco: 2.5),
    205 => (nome: 'Caderno', preco: 18.9),
    _ => (nome: 'Desconhecido', preco: 0.0),
  };
}

void secaoRecord() {
  print('=== Record ===');

  // Um record é um agregado anônimo, imutável e de tamanho fixo. O tipo é
  // definido pela sua "forma": quantos campos posicionais e quais campos
  // nomeados, com quais tipos. Os campos são acessados por nome (p.nome),
  // resolvidos em tempo de compilação, sem busca por chave como num Map.
  final p = buscarProduto(101);
  print(p); // (nome: Caneta, preco: 2.5)
  print(p.nome); // Caneta
  print(p.preco); // 2.5

  // Desestruturação: :nome é atalho para nome: nome.
  final (:nome, :preco) = buscarProduto(205);
  print('$nome custa R\$ ${preco.toStringAsFixed(2)}'); // Caderno custa R$ 18.90

  // Igualdade ESTRUTURAL: dois records são iguais se têm a mesma forma e
  // campos iguais, mesmo sendo objetos criados em lugares diferentes.
  // (Uma classe comum, sem sobrescrever ==, compararia por identidade.)
  final vindoDaFuncao = buscarProduto(101);
  final criadoNaMao = (nome: 'Caneta', preco: 2.5);
  print(vindoDaFuncao == criadoNaMao); // true
  print(vindoDaFuncao.hashCode == criadoNaMao.hashCode); // true

  final outroPreco = (nome: 'Caneta', preco: 3.0);
  print(vindoDaFuncao == outroPreco); // false
  print('');
}

// ---------------------------------------------------------------------------
// 6. Enum aprimorado (enhanced enum) com campo e método
// ---------------------------------------------------------------------------

/// Cada categoria de produto tem uma alíquota de imposto.
///
/// Um enum aprimorado é uma classe com um número fixo de instâncias
/// constantes, criadas em tempo de compilação. Cada valor é um objeto único
/// (singleton) com seus próprios campos; não dá para criar novas instâncias.
enum Categoria {
  alimento(0.07),
  vestuario(0.12),
  eletronico(0.18);

  // O construtor precisa ser const, e os campos, final.
  const Categoria(this.taxaImposto);

  final double taxaImposto;

  double precoComImposto(double preco) => preco * (1 + taxaImposto);
}

void secaoEnum() {
  print('=== Enum aprimorado ===');

  print(Categoria.eletronico); // Categoria.eletronico
  print(Categoria.eletronico.name); // eletronico
  print(Categoria.eletronico.index); // 2  (posição na declaração)

  // values é uma List<Categoria> com todos os valores, na ordem declarada.
  for (final c in Categoria.values) {
    print('${c.name}: ${(c.taxaImposto * 100).toStringAsFixed(0)}%');
  }
  // alimento: 7%
  // vestuario: 12%
  // eletronico: 18%

  print(Categoria.alimento.precoComImposto(18.9).toStringAsFixed(2)); // 20.22
  print(Categoria.vestuario.precoComImposto(50).toStringAsFixed(2)); // 56.00
  print(Categoria.eletronico.precoComImposto(100).toStringAsFixed(2)); // 118.00

  // Como o conjunto de valores é fechado, o switch é verificado quanto à
  // exaustividade: se faltar um caso, o código não compila.
  const categoria = Categoria.vestuario;
  final setor = switch (categoria) {
    Categoria.alimento => 'corredor 1',
    Categoria.vestuario => 'corredor 2',
    Categoria.eletronico => 'balcão',
  };
  print(setor); // corredor 2
  print('');
}

// ---------------------------------------------------------------------------
// 7. Typed data: Uint8List e Float64List
// ---------------------------------------------------------------------------
void secaoTypedData() {
  print('=== Uint8List x Float64List ===');

  // Uma List<int> comum guarda referências a objetos int. Já um Uint8List é
  // um bloco contíguo de BYTES brutos: cada posição ocupa exatamente 8 bits,
  // sem sinal (0 a 255). Também tem tamanho fixo.
  //
  // Cenário: a balança da loja envia leituras como bytes.
  final bytesBalanca = Uint8List(4);

  // 300 não cabe em 8 bits. Não há erro nem exceção: só os 8 bits menos
  // significativos são armazenados (equivale a 300 & 0xFF).
  //   300 = 0b1_0010_1100  ->  guarda 0b0010_1100 = 44
  bytesBalanca[0] = 300;
  bytesBalanca[1] = 255;
  bytesBalanca[2] = 256; // 0b1_0000_0000 -> 0
  bytesBalanca[3] = -1; // complemento de dois: ...1111_1111 -> 255

  print(bytesBalanca[0]); // 44
  print(300 & 0xFF); // 44
  print(bytesBalanca); // [44, 255, 0, 255]
  print(bytesBalanca.lengthInBytes); // 4   (1 byte por elemento)

  // Float64List: bloco contíguo de doubles IEEE 754 de 64 bits (8 bytes cada).
  // O mesmo 300 é guardado inteiro, sem truncamento, porque cabe no formato.
  final pesosEmKg = Float64List(2);
  pesosEmKg[0] = 300; // o literal int vira 300.0 no contexto double
  pesosEmKg[1] = 0.1;

  print(pesosEmKg[0]); // 300.0
  print(pesosEmKg); // [300.0, 0.1]
  print(pesosEmKg.lengthInBytes); // 16  (8 bytes por elemento)
}
