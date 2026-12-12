// 07_condicionais.dart
//
// Estruturas condicionais em Dart 3, classificando o resultado dos alunos
// de uma turma.
//
// Executar com:  dart run 07_condicionais.dart
//
// COMO O COMPILADOR TRADUZ CONDICIONAIS (visão de alto nível)
//
// No código de máquina não existe "if": existem TESTES (comparações que
// ajustam flags ou produzem um booleano) e DESVIOS (saltos condicionais e
// incondicionais). Um if/else vira, de forma simplificada:
//
//       avalia a condição
//       se for falsa, salta para ELSE      <- desvio condicional
//       ...código do bloco then...
//       salta para FIM                     <- desvio incondicional
//   ELSE:
//       ...código do bloco else...
//   FIM:
//
// O ternário gera o mesmo esquema (ou, quando possível, uma instrução de
// "movimento condicional", sem salto). && e || viram saltos que pulam o
// lado direito: é assim que o curto-circuito é implementado.
//
// Um switch pode ser compilado de várias formas, à escolha do compilador:
//   - uma cadeia de comparações (if / else if / ...), testando caso a caso;
//   - uma busca binária, quando há muitos casos ordenáveis;
//   - uma TABELA DE SALTOS (jump table), quando os casos são inteiros
//     densos: o valor vira um índice num vetor de endereços e o desvio é
//     feito em tempo constante, sem testar os casos um por um.
// Com padrões (Dart 3), o compilador monta uma árvore de decisão com os
// testes de tipo, de valor e de desestruturação, e usa essa mesma análise
// para verificar exaustividade.

void main() {
  secaoIfElse();
  secaoTernario();
  secaoSwitchExpression();
  secaoIfCase();
  secaoSwitchStatement();
  secaoSealed();
}

/// A turma usada nos exemplos: uma lista de records nomeados.
const turma = [
  (nome: 'Ana', media: 8.5, faltas: 2),
  (nome: 'Bruno', media: 6.0, faltas: 4),
  (nome: 'Carla', media: 3.5, faltas: 0),
  (nome: 'Davi', media: 9.0, faltas: 20),
];

const limiteDeFaltas = 15;

// ---------------------------------------------------------------------------
// 1. if / else: a condição precisa ser bool
// ---------------------------------------------------------------------------
void secaoIfElse() {
  print('=== if / else ===');

  final (:nome, :media, :faltas) = turma[1]; // Bruno

  // A condição de um if precisa ter tipo estático bool. Não há conversão
  // implícita de números, strings ou null para bool.
  //   if (faltas) { }
  //   ERRO: Conditions must have a static type of 'bool'.
  final temFrequencia = faltas <= limiteDeFaltas;
  if (temFrequencia) {
    print('$nome tem frequência suficiente');
  } else {
    print('$nome excedeu o limite de faltas');
  }
  // Bruno tem frequência suficiente

  // Cadeia else if: os testes são feitos em ordem e o primeiro verdadeiro
  // vence; os demais nem são avaliados.
  if (media >= 7) {
    print('$nome: aprovado');
  } else if (media >= 5) {
    print('$nome: em recuperação');
  } else {
    print('$nome: reprovado');
  }
  // Bruno: em recuperação
  print('');
}

// ---------------------------------------------------------------------------
// 2. Operador ternário: condicional como EXPRESSÃO
// ---------------------------------------------------------------------------
void secaoTernario() {
  print('=== ternário ===');

  // if/else é um COMANDO (não produz valor). O ternário cond ? a : b é uma
  // EXPRESSÃO: produz um valor e pode aparecer em qualquer lugar onde se
  // espera um valor (inicialização, argumento, interpolação...).
  for (final aluno in turma) {
    final posicao = aluno.media >= 7 ? 'acima' : 'abaixo';
    print('${aluno.nome}: $posicao da média');
  }
  // Ana: acima da média
  // Bruno: abaixo da média
  // Carla: abaixo da média
  // Davi: acima da média

  // Direto dentro de uma interpolação:
  final faltasDavi = turma[3].faltas;
  print('Davi ${faltasDavi > limiteDeFaltas ? 'excedeu' : 'respeitou'} o limite');
  // Davi excedeu o limite

  // Bônus: dentro de literais de coleção existe o "collection if", que
  // inclui ou não um elemento.
  final destaques = [
    for (final aluno in turma)
      if (aluno.media >= 8) aluno.nome,
  ];
  print(destaques); // [Ana, Davi]
  print('');
}

// ---------------------------------------------------------------------------
// 3. switch expression com padrões relacionais
// ---------------------------------------------------------------------------

/// Classifica a média. Cada "caso" é um padrão relacional: >= 7 casa se
/// media >= 7. Os padrões são testados de cima para baixo e o primeiro que
/// casa decide o resultado; por isso >= 5 só é alcançado se >= 7 falhou.
/// O _ (curinga) casa com qualquer valor e garante a exaustividade.
String classificar(num media) => switch (media) {
      >= 7 => 'Aprovado',
      >= 5 => 'Recuperação',
      _ => 'Reprovado',
    };

/// Padrões podem ser combinados com || e &&.
String conceito(num media) => switch (media) {
      < 0 || > 10 => 'inválida',
      >= 9 => 'A',
      >= 7 => 'B',
      >= 5 => 'C',
      >= 3 => 'D',
      _ => 'E',
    };

void secaoSwitchExpression() {
  print('=== switch expression ===');

  for (final aluno in turma) {
    print('${aluno.nome}: ${aluno.media} -> ${classificar(aluno.media)} '
        '(conceito ${conceito(aluno.media)})');
  }
  // Ana: 8.5 -> Aprovado (conceito B)
  // Bruno: 6.0 -> Recuperação (conceito C)
  // Carla: 3.5 -> Reprovado (conceito D)
  // Davi: 9.0 -> Aprovado (conceito A)

  // Valores na fronteira:
  print(classificar(7)); // Aprovado
  print(classificar(4.99)); // Reprovado
  print(conceito(10.5)); // inválida

  // Assim como o ternário, switch expression é uma EXPRESSÃO: cada braço
  // produz um valor, e não existe break nem fall-through.
  print('');
}

// ---------------------------------------------------------------------------
// 4. if-case: testar um padrão e desestruturar ao mesmo tempo
// ---------------------------------------------------------------------------
void secaoIfCase() {
  print('=== if-case ===');

  // Simula respostas de uma API, já decodificadas de JSON. Os valores são
  // Object? porque o JSON pode trazer qualquer coisa.
  final List<Map<String, Object?>> respostas = [
    {'nome': 'Ana', 'nota': 8},
    {'nome': 'Eva', 'nota': '7'}, // nota veio como String
    {'nome': 'Caio'}, // sem a chave nota
    {'nome': 'Bia', 'nota': 11}, // fora do intervalo
  ];

  // if (valor case padrão when guarda) — o bloco só executa se:
  //   1) o valor for um Map com as chaves 'nome' e 'nota';
  //   2) 'nome' for String e 'nota' for int (testes de tipo);
  //   3) a guarda (when) for verdadeira.
  // Se casar, as variáveis nome e n ficam disponíveis, já com os tipos
  // String e int, sem casts manuais. Chaves extras no Map são permitidas.
  for (final json in respostas) {
    if (json case {'nome': String nome, 'nota': int n} when n >= 0 && n <= 10) {
      print('$nome: nota $n -> ${classificar(n)}');
    } else {
      print('JSON inválido: $json');
    }
  }
  // Ana: nota 8 -> Aprovado
  // JSON inválido: {nome: Eva, nota: 7}
  // JSON inválido: {nome: Caio}
  // JSON inválido: {nome: Bia, nota: 11}

  // O mesmo vale para records. Um padrão de record precisa citar todos os
  // campos; cada campo pode ter um subpadrão (aqui: relacional e constante).
  final carla = turma[2];
  if (carla case (nome: final nome, media: < 5, faltas: 0)) {
    print('$nome: nota baixa, mas frequência perfeita');
  }
  // Carla: nota baixa, mas frequência perfeita
  print('');
}

// ---------------------------------------------------------------------------
// 5. switch statement: vários casos, sem break e sem fall-through
// ---------------------------------------------------------------------------
void comentarConceito(String conceito) {
  switch (conceito) {
    // Um caso VAZIO (sem corpo) compartilha o corpo do caso seguinte:
    // 'A' e 'B' executam o mesmo print.
    case 'A':
    case 'B':
      print('$conceito: bom desempenho');
    // Não há break acima, e mesmo assim a execução NÃO continua no caso 'C'.
    // Em Dart 3, um caso COM corpo termina implicitamente: não existe
    // fall-through. (Em C e Java, esquecer o break faz a execução "cair" no
    // caso seguinte; em Dart isso simplesmente não acontece.)
    case 'C':
      print('$conceito: desempenho regular');
    // Alternativa moderna aos casos vazios: o padrão "ou" (||).
    case 'D' || 'E':
      print('$conceito: precisa melhorar');
    default:
      print('$conceito: conceito desconhecido');
  }
  // Se for preciso pular explicitamente para outro caso, existe
  // "continue rotulo;", mas isso raramente é necessário.
}

void secaoSwitchStatement() {
  print('=== switch statement ===');

  for (final c in ['A', 'B', 'C', 'E', 'Z']) {
    comentarConceito(c);
  }
  // A: bom desempenho
  // B: bom desempenho
  // C: desempenho regular
  // E: precisa melhorar
  // Z: conceito desconhecido
  print('');
}

// ---------------------------------------------------------------------------
// 6. sealed class e switch exaustivo
// ---------------------------------------------------------------------------

/// sealed: a classe é implicitamente abstrata (não pode ser instanciada) e
/// só pode ter subtipos diretos declarados NESTA biblioteca (arquivo). Assim
/// o compilador conhece a lista completa de subtipos e consegue provar se
/// um switch cobre todos os casos.
sealed class Resultado {
  const Resultado(this.aluno);
  final String aluno;
}

class Aprovado extends Resultado {
  const Aprovado(super.aluno, this.media);
  final double media;
}

class Recuperacao extends Resultado {
  const Recuperacao(super.aluno, this.pontosQueFaltam);
  final double pontosQueFaltam;
}

class Reprovado extends Resultado {
  const Reprovado(super.aluno, this.motivo);
  final String motivo;
}

Resultado avaliar(String aluno, double media, int faltas) {
  if (faltas > limiteDeFaltas) return Reprovado(aluno, 'faltas');
  return switch (media) {
    >= 7 => Aprovado(aluno, media),
    >= 5 => Recuperacao(aluno, 7 - media),
    _ => Reprovado(aluno, 'nota'),
  };
}

/// Switch EXAUSTIVO sobre a sealed class: não há default nem _. O compilador
/// verifica que Aprovado, Recuperacao e Reprovado cobrem todos os subtipos
/// de Resultado. Se alguém remover um caso, ou criar uma nova subclasse de
/// Resultado sem tratá-la aqui, o código deixa de compilar:
///   ERRO: The type 'Resultado' isn't exhaustively matched by the switch
///   cases since it doesn't match 'Reprovado()'.
///
/// Os casos usam padrões de objeto: Aprovado(:final media) testa o tipo e
/// extrai o campo media numa variável de mesmo nome.
String mensagem(Resultado resultado) => switch (resultado) {
      Aprovado(:final aluno, :final media) =>
        '$aluno: aprovação com média $media',
      Recuperacao(:final aluno, :final pontosQueFaltam) =>
        '$aluno: recuperação (faltam $pontosQueFaltam ponto(s))',
      Reprovado(:final aluno, :final motivo) => '$aluno: reprovação por $motivo',
    };

void secaoSealed() {
  print('=== sealed class + switch exaustivo ===');

  for (final (:nome, :media, :faltas) in turma) {
    print(mensagem(avaliar(nome, media, faltas)));
  }
  // Ana: aprovação com média 8.5
  // Bruno: recuperação (faltam 1.0 ponto(s))
  // Carla: reprovação por nota
  // Davi: reprovação por faltas
}
