// Entrada e saída padrão: lê nomes e notas até o fim da entrada
import 'dart:io';

void main() {
  stdout.write('Quantos alunos? ');
  final n = int.parse(stdin.readLineSync()!);
  print('');
  var soma = 0.0;
  for (var i = 1; i <= n; i++) {
    final partes = stdin.readLineSync()!.split(' ');
    final nome = partes[0];
    final nota = double.parse(partes[1]);
    soma += nota;
    stdout.writeln('$i. $nome: ${nota.toStringAsFixed(1)}');
  }
  print('Média: ${(soma / n).toStringAsFixed(2)}');
  final resto = stdin.readLineSync();
  print('Resto da entrada: $resto');
}
