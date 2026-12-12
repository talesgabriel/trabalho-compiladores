/* main.c - linha de comando do dart2py
 *
 *   dart2py entrada.dart               escreve o Python na saída padrão
 *   dart2py entrada.dart -o saida.py   escreve em arquivo (e copia dart_rt.py ao lado)
 *   dart2py entrada.dart --tokens      mostra os tokens (análise léxica)
 *   dart2py entrada.dart --ast         mostra a árvore sintática
 *   dart2py entrada.dart --check       só verifica a sintaxe
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ast.h"
#include "tokens.h"
#include "codegen.h"
#include <sys/stat.h>

int yyparse(void);

int main(int argc, char **argv) {
    const char *entrada = NULL, *saida = NULL;
    int tokens = 0, ast = 0, check = 0;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-o") && i + 1 < argc) saida = argv[++i];
        else if (!strcmp(argv[i], "--tokens")) tokens = 1;
        else if (!strcmp(argv[i], "--ast")) ast = 1;
        else if (!strcmp(argv[i], "--check")) check = 1;
        else entrada = argv[i];
    }
    if (!entrada) {
        fprintf(stderr, "uso: %s entrada.dart [-o saida.py] [--tokens | --ast | --check]\n", argv[0]);
        return 2;
    }
    FILE *f = fopen(entrada, "r");
    if (!f) { perror(entrada); return 1; }
    arquivo_atual = entrada;

    tokens_reset();
    lexer_ler_arquivo(f);
    fclose(f);
    tokens_preprocessar();
    if (tokens) { tokens_imprimir(); return 0; }

    yyparse();
    if (ast) { ast_print(raiz, 0); return 0; }
    if (check) { printf("OK: %s é sintaticamente válido\n", entrada); return 0; }

    FILE *out = stdout;
    if (saida) {
        /* cria as pastas do caminho de saída, se faltarem */
        char *dir = strdup(saida);
        for (char *p = dir + 1; *p; p++)
            if (*p == '/') { *p = 0; mkdir(dir, 0755); *p = '/'; }
        free(dir);
        if (!(out = fopen(saida, "w"))) { perror(saida); return 1; }
    }
    gerar_python(raiz, out, entrada);
    if (out != stdout) {
        fclose(out);
        escrever_runtime(saida);
    }
    return 0;
}
