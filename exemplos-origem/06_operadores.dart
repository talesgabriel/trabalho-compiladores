// 06_operadores.dart
//
// Operadores em Dart 3, com o tema de física 2D (posição, velocidade,
// gravidade, partículas).
//
// Executar com:  dart run 06_operadores.dart
//
// Tabela resumida de precedência, da MAIOR para a MENOR:
//   pós-fixos           expr++  expr--  ()  []  .  ?.  !
//   prefixos (unários)  -expr  !expr  ~expr  ++expr  --expr  await
//   multiplicativos     *  /  %  ~/
//   aditivos            +  -
//   deslocamento        <<  >>  >>>
//   bit a bit           &   depois ^   depois |
//   relacionais         >=  >  <=  <  as  is  is!
//   igualdade           ==  !=
//   lógico E            &&
//   lógico OU           ||
//   se-nulo             ??
//   condicional         cond ? a : b
//   cascata             ..  ?..
//   atribuição          =  *=  /=  +=  -=  ??=  ...

void main() {
  secaoPrecedencia();
  secaoAssociatividade();
  secaoDivisao();
  secaoModulo();
  secaoCurtoCircuito();
  secaoAtribuicaoSeNulo();
  secaoCascata();
  secaoSobrecarga();
}

// ---------------------------------------------------------------------------
// 1. Precedência
// ---------------------------------------------------------------------------
void secaoPrecedencia() {
  print('=== precedência ===');

  // * tem precedência maior que +, então 3 * 4 é calculado primeiro.
  // O parser monta a árvore 2 + (3 * 4).
  print(2 + 3 * 4); // 14
  print((2 + 3) * 4); // 20   (parênteses mudam a árvore)

  // Física: posição final s = s0 + v * t, sem precisar de parênteses.
  const s0 = 10;
  const v = 3;
  const t = 4;
  print(s0 + v * t); // 22

  // Unário prefixo (-) tem precedência maior que os multiplicativos:
  // -v * t é (-v) * t.
  print(-v * t); // -12
  print('');
}

// ---------------------------------------------------------------------------
// 2. Associatividade
// ---------------------------------------------------------------------------
void secaoAssociatividade() {
  print('=== associatividade ===');

  // Operadores binários aritméticos são associativos à ESQUERDA: com
  // precedências iguais, agrupa-se da esquerda para a direita.
  // 20 - 5 - 3  ==  (20 - 5) - 3
  print(20 - 5 - 3); // 12
  print(20 - (5 - 3)); // 18   (o agrupamento oposto dá outro resultado)

  // A atribuição é associativa à DIREITA:
  // vx = vy = 0  ==  vx = (vy = 0)
  // Primeiro vy recebe 0; o valor da expressão (vy = 0) é então
  // atribuído a vx. Útil para zerar a velocidade nos dois eixos.
  double vx, vy;
  vx = vy = 0;
  print('vx=$vx vy=$vy'); // vx=0.0 vy=0.0

  // Os operadores de igualdade e relacionais NÃO são associativos:
  // a == b == c  e  0 < x < 10  são erros de sintaxe em Dart.
  print('');
}

// ---------------------------------------------------------------------------
// 3. / (sempre double) versus ~/ (divisão inteira)
// ---------------------------------------------------------------------------
void secaoDivisao() {
  print('=== / x ~/ ===');

  // / SEMPRE devolve double, mesmo com dois int e mesmo quando a divisão é
  // exata. Velocidade média: 7 m em 2 s.
  print(7 / 2); // 3.5
  print(6 / 2); // 3.0   (double, não int)

  // int pixels = 7 / 2;
  //   ERRO: A value of type 'double' can't be assigned to a variable of
  //   type 'int'.

  // ~/ é a divisão inteira: devolve int, truncando em direção ao zero.
  // Útil, por exemplo, para converter coordenadas em células de uma grade.
  print(7 ~/ 2); // 3
  print(-7 ~/ 2); // -3   (trunca para o zero, não arredonda para baixo)
  print(7.9 ~/ 2); // 3    (aceita double, mas o resultado é int)

  const larguraTela = 805;
  const tamanhoCelula = 100;
  print(larguraTela ~/ tamanhoCelula); // 8   (células inteiras que cabem)
  print('');
}

// ---------------------------------------------------------------------------
// 4. % com operando negativo
// ---------------------------------------------------------------------------
void secaoModulo() {
  print('=== % com negativos ===');

  // Em Dart, % é o módulo EUCLIDIANO: o resultado é sempre >= 0, qualquer
  // que seja o sinal dos operandos. (Em C, Java e JavaScript, -7 % 3 dá -1.)
  print(7 % 3); // 1
  print(-7 % 3); // 2    (-7 = 3 * (-3) + 2)
  print(7 % -3); // 1
  print(-7.5 % 2); // 0.5

  // Para o resto com o sinal do dividendo (como em C/JS), use remainder.
  print((-7).remainder(3)); // -1

  // Física: normalizar um ângulo para o intervalo [0, 360).
  // Com o % euclidiano, ângulos negativos já caem no intervalo certo.
  const angulo = -30;
  print(angulo % 360); // 330
  print(750 % 360); // 30
  print('');
}

// ---------------------------------------------------------------------------
// 5. Curto-circuito em &&, || e ??
// ---------------------------------------------------------------------------

// Funções com efeito colateral (print) para provar se foram ou não chamadas.
bool verificarColisao() {
  print('  -> verificarColisao() executada');
  return true;
}

double atritoPadrao() {
  print('  -> atritoPadrao() executada');
  return 0.3;
}

/// Coeficiente de atrito por superfície; null quando não cadastrada.
double? lerAtrito(String superficie) => switch (superficie) {
      'gelo' => 0.05,
      'asfalto' => 0.7,
      _ => null,
    };

void secaoCurtoCircuito() {
  print('=== curto-circuito ===');

  final velocidade = 0.0; // a partícula está parada

  // &&: se a esquerda é false, o resultado já é false e a direita NÃO é
  // avaliada. Não faz sentido verificar colisão de algo parado.
  print(velocidade > 0 && verificarColisao()); // false   (nenhuma linha "->")

  // ||: se a esquerda é true, o resultado já é true e a direita NÃO é
  // avaliada.
  print(velocidade == 0 || verificarColisao()); // true    (nenhuma linha "->")

  // Quando a esquerda não decide o resultado, a direita é avaliada.
  // O print de dentro da função aparece ANTES, porque o argumento do
  // print externo precisa ser calculado primeiro.
  print(velocidade > 0 || verificarColisao());
  //   -> verificarColisao() executada
  // true

  // ??: se a esquerda não é null, a direita NÃO é avaliada.
  print(lerAtrito('gelo') ?? atritoPadrao()); // 0.05    (nenhuma linha "->")

  print(lerAtrito('areia') ?? atritoPadrao());
  //   -> atritoPadrao() executada
  // 0.3
  print('');
}

// ---------------------------------------------------------------------------
// 6. ??= (atribuição se nulo)
// ---------------------------------------------------------------------------
void secaoAtribuicaoSeNulo() {
  print('=== ??= ===');

  // x ??= valor  atribui SOMENTE se x for null; caso contrário, não faz
  // nada (e nem avalia o lado direito).
  final constantes = <String, double>{};

  constantes['gravidade'] ??= 9.8; // era null -> recebe 9.8
  constantes['gravidade'] ??= 1.6; // já tem valor -> nada muda
  print(constantes['gravidade']); // 9.8

  constantes['atrito'] ??= atritoPadrao();
  //   -> atritoPadrao() executada
  constantes['atrito'] ??= atritoPadrao(); // não executa de novo
  print(constantes); // {gravidade: 9.8, atrito: 0.3}
  print('');
}

// ---------------------------------------------------------------------------
// 7. Operador cascata (..)
// ---------------------------------------------------------------------------
class Particula {
  String nome = '';
  double x = 0;
  double y = 0;
  double? massa;

  void mover(double dx, double dy) {
    x += dx;
    y += dy;
  }

  @override
  String toString() => '$nome em ($x, $y)';
}

void secaoCascata() {
  print('=== cascata ===');

  // obj..a()..b = 1  executa várias operações sobre o MESMO objeto e a
  // expressão inteira vale o próprio objeto (não o retorno dos métodos).
  // Equivale a: final tmp = Particula(); tmp.nome = ...; tmp.mover(...);
  final eletron = Particula()
    ..nome = 'elétron'
    ..mover(1, 2)
    ..mover(0.5, -1);
  print(eletron); // elétron em (1.5, 1.0)

  // ??= também funciona em campos anuláveis.
  eletron.massa ??= 9.1e-31;
  eletron.massa ??= 1.0; // ignorado: massa já tem valor
  print(eletron.massa); // 9.1e-31

  // Sem cascata, add devolve void e não daria para encadear. Com cascata,
  // o resultado é a própria lista.
  final trajetoria = <String>[]
    ..add('t=0')
    ..add('t=1')
    ..add('t=2');
  print(trajetoria); // [t=0, t=1, t=2]

  // ?.. é a cascata condicional: não faz nada se o objeto for null.
  print('');
}

// ---------------------------------------------------------------------------
// 8. Sobrecarga de operadores: classe imutável Vetor
// ---------------------------------------------------------------------------

/// Vetor 2D imutável: os campos são final e cada operação devolve um NOVO
/// Vetor, sem alterar os operandos.
class Vetor {
  const Vetor(this.x, this.y);

  final double x;
  final double y;

  // Operadores em Dart são métodos de instância com nome especial.
  // a + b  é açúcar sintático para  a.+(b): o operando da ESQUERDA é o
  // receptor e define QUAL método + será chamado; o da direita é apenas o
  // argumento.
  Vetor operator +(Vetor outro) => Vetor(x + outro.x, y + outro.y);

  // Multiplicação por escalar: Vetor * double.
  Vetor operator *(double k) => Vetor(x * k, y * k);

  // Menos unário: não recebe parâmetro. (O - binário teria um parâmetro.)
  Vetor operator -() => Vetor(-x, -y);

  // == precisa receber Object (assinatura herdada de Object) e testar o tipo.
  @override
  bool operator ==(Object other) =>
      other is Vetor && other.x == x && other.y == y;

  // Regra: se a == b, então a.hashCode == b.hashCode. Como == compara x e y,
  // o hash é calculado a partir dos mesmos campos. Sem isso, Set e Map
  // (tabelas hash) tratariam vetores iguais como diferentes.
  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Vetor($x, $y)';
}

void secaoSobrecarga() {
  print('=== sobrecarga em Vetor ===');

  const a = Vetor(1, 2);
  const b = Vetor(3, -1);

  print(a + b); // Vetor(4.0, 1.0)
  print(a * 2); // Vetor(2.0, 4.0)
  print(-a); // Vetor(-1.0, -2.0)

  // O operando da esquerda define o método: a * 2 chama Vetor.*, mas
  // 2 * a chamaria int.*, que só aceita num.
  // print(2 * a);
  //   ERRO: The argument type 'Vetor' can't be assigned to the parameter
  //   type 'num'.

  // A sobrecarga NÃO altera a precedência nem a associatividade: elas são
  // fixadas pela gramática, não pela classe. * continua antes de +, e o
  // unário - continua antes de ambos.
  print(a + b * 2); // Vetor(7.0, 0.0)    a + (b * 2)
  print((a + b) * 2); // Vetor(8.0, 2.0)
  print(-a + b); // Vetor(2.0, -3.0)   (-a) + b

  // Física: posição após t segundos com velocidade constante.
  const posicaoInicial = Vetor(0, 10);
  const velocidade = Vetor(2, 0);
  print(posicaoInicial + velocidade * 3); // Vetor(6.0, 10.0)

  // == por valor, com hashCode consistente.
  final c = Vetor(1, 2); // sem const: objeto novo
  print(a == c); // true    (mesmos x e y)
  print(identical(a, c)); // false   (objetos diferentes)
  print({a, c, Vetor(1.0, 2.0)}.length); // 1   (o Set reconhece como iguais)
}
