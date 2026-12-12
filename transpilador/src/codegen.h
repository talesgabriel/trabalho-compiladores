/* codegen.h - geração de código Python a partir da AST */
#ifndef CODEGEN_H
#define CODEGEN_H

#include <stdio.h>
#include "ast.h"

void gerar_python(Node *prog, FILE *out, const char *origem);

/* Grava dart_rt.py (biblioteca de suporte) na pasta do arquivo de saída */
void escrever_runtime(const char *caminho_saida);

/* Analisa uma expressão Dart contida em um texto (interpolação ${...}) */
Node *analisar_expressao(const char *texto, int linha);

#endif
