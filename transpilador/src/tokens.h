/* tokens.h - vetor de tokens e pré-processamento entre o léxico e o sintático */
#ifndef TOKENS_H
#define TOKENS_H

#include <stdio.h>

typedef struct {
    int t;        /* tipo do token (parser.tab.h) */
    char *s;      /* texto, para ID, literais e COMPOUND */
    int line;
} Tok;

extern Tok *toks;
extern int ntoks;

void tokens_reset(void);
void tokens_add(int t, const char *s, int line);
void tokens_preprocessar(void);
const char *nome_token(int t);
void tokens_imprimir(void);

/* lexer.l */
void lexer_ler_arquivo(FILE *f);
void lexer_ler_texto(const char *texto, int linha);

/* yylex usado pelo Bison: devolve os tokens do vetor */
int yylex(void);

extern const char *arquivo_atual;
extern int linha_atual;

#endif
