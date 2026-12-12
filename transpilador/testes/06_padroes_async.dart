// Padrões de Dart 3, geradores e async/await
sealed class Forma {}

class Circulo extends Forma {
  Circulo(this.raio);
  final double raio;
}

class Retangulo extends Forma {
  Retangulo(this.largura, this.altura);
  final double largura, altura;
}

double area(Forma f) => switch (f) {
      Circulo(:final raio) => 3 * raio * raio,
      Retangulo(largura: final l, altura: final a) => l * a,
    };

String faixa(int idade) => switch (idade) {
      < 0 => 'inválida',
      < 18 => 'menor',
      >= 18 && < 60 => 'adulto',
      _ => 'idoso',
    };

(int, int) divisao(int a, int b) => (a ~/ b, a % b);

Iterable<int> pares(int limite) sync* {
  for (var i = 0; i <= limite; i += 2) {
    yield i;
  }
}

Future<String> buscar(String id) async {
  await Future.delayed(const Duration(milliseconds: 10));
  if (id.isEmpty) throw ArgumentError('id vazio');
  return 'item $id';
}

Future<void> main() async {
  print(area(Circulo(2)));
  print(area(Retangulo(3, 4)));
  for (final idade in [-1, 10, 30, 70]) {
    print(faixa(idade));
  }

  final (q, r) = divisao(17, 5);
  print('$q resto $r');

  final pedido = {'cliente': 'Ana', 'total': 42};
  if (pedido case {'cliente': String c, 'total': int t} when t > 40) {
    print('$c gastou $t');
  }

  print(pares(8).toList());
  print(pares(100).where((n) => n % 3 == 0).take(3).toList());

  print(await buscar('7'));
  try {
    await buscar('');
  } on ArgumentError catch (e) {
    print('erro: ${e.message}');
  }
  final todos = await Future.wait([buscar('1'), buscar('2')]);
  print(todos);
}
