// Classes, enums, records, cascata, coleções e exceções
class Ponto {
  Ponto(this.x, this.y);
  Ponto.origem() : x = 0, y = 0;
  final double x;
  final double y;

  double get norma2 => x * x + y * y;

  Ponto operator +(Ponto o) => Ponto(x + o.x, y + o.y);

  @override
  String toString() => 'Ponto($x, $y)';
}

class Contador {
  int _valor = 0;
  static int instancias = 0;

  Contador() {
    instancias++;
  }

  int get valor => _valor;
  void incrementar([int passo = 1]) => _valor += passo;
}

enum Prioridade { baixa, media, alta }

class SaldoInsuficiente implements Exception {
  const SaldoInsuficiente(this.falta);
  final double falta;
  @override
  String toString() => 'SaldoInsuficiente: faltam $falta';
}

double sacar(double saldo, double valor) {
  if (valor > saldo) throw SaldoInsuficiente(valor - saldo);
  return saldo - valor;
}

void main() {
  final a = Ponto(1, 2);
  final b = Ponto.origem();
  print(a + b);
  print(a.norma2);

  final c = Contador()
    ..incrementar()
    ..incrementar(5);
  Contador();
  print('${c.valor} ${Contador.instancias}');

  print(Prioridade.alta);
  print(Prioridade.media.index);
  print(Prioridade.values.map((p) => p.name).toList());

  final r = (nome: 'Ana', idade: 20);
  print(r);
  print(r.nome);

  final pares = [for (var i = 1; i <= 3; i++) i * 2];
  print(pares);
  final notas = {'Ana': 8.5, 'Rui': 6.0};
  final aprovados = [
    for (final nome in notas.keys)
      if (notas[nome]! >= 7) nome,
  ];
  print(aprovados);
  print({...notas, 'Lia': 9.0}.length);

  try {
    print(sacar(100, 30));
    print(sacar(50, 80));
  } on SaldoInsuficiente catch (e) {
    print(e);
  } finally {
    print('fim');
  }

  try {
    int.parse('x');
  } on FormatException {
    print('número inválido');
  }
}
