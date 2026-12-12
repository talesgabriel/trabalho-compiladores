// 11_lambdas_callbacks.dart
//
// Lambdas, callbacks e funções de ordem superior em Dart 3, implementando um
// pipeline de filtros de imagem simulado. A "imagem" é uma List<int> de
// pixels em tons de cinza (0 = preto, 255 = branco).
//
// Executar com:  dart run 11_lambdas_callbacks.dart
//
// SUBPROGRAMAS COMO PARÂMETRO
// Em C# é preciso declarar um tipo "delegate" para passar um método como
// argumento; em Java, uma interface funcional. Dart não tem palavra-chave
// delegate porque funções já são valores de PRIMEIRA CLASSE: podem ser
// guardadas em variáveis, passadas como argumento, devolvidas por funções e
// colocadas em coleções, como qualquer int ou String. O tipo de uma função é
// ESTRUTURAL (definido pela assinatura): qualquer função que recebe int e
// devolve int tem o tipo int Function(int).

void main() {
  secaoTypedefECallback();
  secaoLambdas();
  secaoFabrica();
  secaoComposicao();
  secaoMapWhereFoldReduce();
}

/// typedef dá um NOME a um tipo de função. Não cria um tipo novo: Filtro é
/// apenas um apelido para int Function(int).
typedef Filtro = int Function(int);

/// A imagem de exemplo: 6 pixels.
const List<int> imagem = [12, 80, 130, 200, 250, 45];

// ---------------------------------------------------------------------------
// 1. typedef e callback: aplicar recebe o filtro como parâmetro
// ---------------------------------------------------------------------------

/// Aplica [filtro] a cada pixel. O filtro é um CALLBACK: aplicar não sabe o
/// que ele faz, apenas o chama ("delega" a ele) para cada pixel.
///
/// [aoConcluir] é um callback opcional (tipo de função anulável). ?.call só
/// chama a função se ela não for null.
List<int> aplicar(
  List<int> pixels,
  Filtro filtro, {
  void Function(int quantidade)? aoConcluir,
}) {
  final resultado = <int>[];
  for (final p in pixels) {
    resultado.add(filtro(p)); // chamada indireta, através do parâmetro
  }
  aoConcluir?.call(resultado.length);
  return resultado;
}

/// Uma função de topo comum também é um Filtro: basta ter a assinatura certa.
int inverter(int p) => 255 - p;

void secaoTypedefECallback() {
  print('=== typedef e callback ===');

  // Passa a função inverter SEM chamá-la (tear-off).
  print(aplicar(imagem, inverter)); // [243, 175, 125, 55, 5, 210]

  // Passa também o callback de conclusão, como lambda.
  aplicar(
    imagem,
    inverter,
    aoConcluir: (n) => print('  $n pixels processados'),
  );
  //   6 pixels processados

  // Como o tipo é estrutural, qualquer função int -> int serve como Filtro.
  final Filtro f = inverter;
  final Object lambda = (int p) => p;
  print(f(0)); // 255
  print(lambda is Filtro); // true
  print('');
}

// ---------------------------------------------------------------------------
// 2. Lambdas: com seta e com bloco
// ---------------------------------------------------------------------------
void secaoLambdas() {
  print('=== lambdas ===');

  // Lambda (função anônima) com SETA: corpo de uma única expressão.
  // O tipo do parâmetro p é inferido do contexto (Filtro => p é int).
  final Filtro escurecerMetade = (p) => p ~/ 2;
  print(aplicar(imagem, escurecerMetade)); // [6, 40, 65, 100, 125, 22]

  // Lambda com BLOCO: vários comandos e return explícito.
  // Limiarização: cada pixel vira preto ou branco.
  final Filtro limiarizar = (p) {
    if (p >= 128) {
      return 255;
    }
    return 0;
  };
  print(aplicar(imagem, limiarizar)); // [0, 0, 255, 255, 255, 0]

  // A lambda pode ser escrita direto no ponto de chamada.
  print(aplicar(imagem, (p) => p == 250 ? 0 : p)); // [12, 80, 130, 200, 0, 45]
  print('');
}

// ---------------------------------------------------------------------------
// 3. Função que devolve função: fábrica de filtros
// ---------------------------------------------------------------------------

/// Devolve um filtro que soma [delta] a cada pixel (limitado a 0..255).
/// A lambda devolvida CAPTURA delta: cada chamada de brilho cria uma closure
/// com o seu próprio delta, que continua vivo após brilho retornar.
Filtro brilho(int delta) => (p) => (p + delta).clamp(0, 255);

/// Devolve um filtro de contraste: afasta (fator > 1) ou aproxima
/// (fator < 1) cada pixel do cinza médio 128.
Filtro contraste(double fator) =>
    (p) => ((p - 128) * fator + 128).round().clamp(0, 255);

void secaoFabrica() {
  print('=== fábrica de filtros ===');

  final clarear = brilho(40);
  final escurecer = brilho(-50);

  print(aplicar(imagem, clarear)); // [52, 120, 170, 240, 255, 85]
  print(aplicar(imagem, escurecer)); // [0, 30, 80, 150, 200, 0]
  print(aplicar(imagem, contraste(1.5))); // [0, 56, 131, 236, 255, 4]
  print('');
}

// ---------------------------------------------------------------------------
// 4. Composição de funções
// ---------------------------------------------------------------------------

/// Compõe dois filtros: o resultado aplica primeiro [f] e depois [g].
/// (Na notação matemática, g ∘ f.)
Filtro compor(Filtro f, Filtro g) => (p) => g(f(p));

/// Compõe uma lista inteira de filtros, da esquerda para a direita.
/// O valor inicial é a função identidade (p) => p, o "elemento neutro" da
/// composição; cada passo do fold compõe o acumulado com o próximo filtro.
Filtro pipeline(List<Filtro> filtros) =>
    filtros.fold<Filtro>((p) => p, compor);

void secaoComposicao() {
  print('=== composição ===');

  // A ordem importa: composição não é comutativa.
  final clarearEInverter = compor(brilho(40), inverter);
  final inverterEClarear = compor(inverter, brilho(40));
  print(aplicar(imagem, clarearEInverter)); // [203, 135, 85, 15, 0, 170]
  print(aplicar(imagem, inverterEClarear)); // [255, 215, 165, 95, 45, 250]

  // Um pipeline com três etapas vira UM único Filtro.
  final realce = pipeline([brilho(40), inverter, contraste(1.5)]);
  print(aplicar(imagem, realce)); // [241, 139, 64, 0, 0, 191]

  // Pipeline vazio = identidade: a imagem sai igual.
  print(aplicar(imagem, pipeline([]))); // [12, 80, 130, 200, 250, 45]
  print('');
}

// ---------------------------------------------------------------------------
// 5. map, where, fold e reduce
// ---------------------------------------------------------------------------
void secaoMapWhereFoldReduce() {
  print('=== map, where, fold, reduce ===');

  // map: transforma cada elemento com o callback. É o mesmo que aplicar,
  // mas já pronto na biblioteca padrão.
  print(imagem.map(inverter).toList()); // [243, 175, 125, 55, 5, 210]

  // where: mantém só os elementos para os quais o predicado devolve true.
  print(imagem.where((p) => p < 100).toList()); // [12, 80, 45]
  print(imagem.where((p) => p >= 128).length); // 3

  // Encadeando: clareia e depois fica só com os pixels quase brancos.
  print(imagem.map(brilho(40)).where((p) => p > 200).toList()); // [240, 255]

  // fold: reduz a coleção a um valor, partindo de um valor inicial.
  // O callback recebe (acumulado, elemento) e devolve o novo acumulado.
  final soma = imagem.fold(0, (acc, p) => acc + p);
  print(soma); // 717
  print(soma / imagem.length); // 119.5   (brilho médio)

  // reduce: como fold, mas usa o PRIMEIRO elemento como valor inicial.
  final maisClaro = imagem.reduce((a, b) => a > b ? a : b);
  final maisEscuro = imagem.reduce((a, b) => a < b ? a : b);
  print('$maisEscuro..$maisClaro'); // 12..250

  // Por isso reduce falha numa lista vazia (não há primeiro elemento),
  // enquanto fold devolve o valor inicial.
  final vazia = <int>[];
  print(vazia.fold(0, (acc, p) => acc + p)); // 0
  try {
    vazia.reduce((a, b) => a + b);
  } on StateError catch (e) {
    print('StateError: ${e.message}'); // StateError: No element
  }

  // map e where são PREGUIÇOSOS: devolvem um Iterable que só chama o
  // callback quando os elementos são de fato consumidos.
  final preguicoso = imagem.map((p) {
    print('  callback chamado para $p');
    return inverter(p);
  });
  print('nenhum callback chamado ainda'); // nenhum callback chamado ainda
  print(preguicoso.first);
  //   callback chamado para 12
  // 243
}
