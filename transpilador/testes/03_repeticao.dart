// Comandos de repetição: for, for-in, while, do-while, break e continue
void main() {
  for (var i = 0; i < 3; i++) {
    if (i == 1) continue;
    print(i);
  }

  for (int i = 10; i >= 6; i -= 2) {
    print('regressivo $i');
  }

  var pedidos = ['pizza', 'cancelado', 'suco', 'bolo'];
  for (final p in pedidos) {
    if (p == 'cancelado') continue;
    if (p == 'bolo') break;
    print('Pedido: $p');
  }

  var n = 3;
  while (n > 0) {
    print('n = $n');
    n--;
  }

  var tentativas = 0;
  do {
    tentativas++;
    if (tentativas == 2) continue;
    print('tentativa $tentativas');
  } while (tentativas < 3);

  // for cuja condição não é simples: vira while com atualização
  var soma = 0;
  for (var j = 1; soma < 10; j++) {
    if (j == 2) continue;
    soma += j;
  }
  print('soma = $soma');
}
