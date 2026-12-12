// Tipos básicos, variáveis, operadores e saída padrão
void main() {
  var idade = 20;
  final nome = 'Ana';
  double nota = 7.5;
  String? apelido;
  bool ativo = true;
  const limite = 10;

  print('Nome: $nome, idade: $idade');
  print('Nota: ${nota * 2}');
  print(apelido);
  print(apelido ?? 'sem apelido');
  print(ativo);
  print(!ativo);
  print(limite);

  // aritméticos
  print(2 + 3 * 4);
  print(20 - 5 - 3);
  print(5 / 2);
  print(5 ~/ 2);
  print(7 % 3);
  print(-idade);

  // relacionais e lógicos
  print(idade >= 18 && ativo);
  print(idade < 18 || !ativo);
  print(nome == 'Ana');

  // atribuições compostas e incremento
  idade += 5;
  idade++;
  print(idade);
  apelido ??= 'Aninha';
  print('Apelido: $apelido');

  // listas
  var notas = <int>[7, 8];
  notas.add(10);
  print(notas);
  print(notas.length);
  print('Tamanho: ${notas.length}');
  print(nome.toUpperCase());
  print(3.14159.toStringAsFixed(2));
  print(int.parse('42') + 1);
}
