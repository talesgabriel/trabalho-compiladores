/* tokens.c - vetor de tokens e pré-processamento (desambiguação)
 *
 * O Flex lê o arquivo inteiro para um vetor de tokens. Antes de entregar os
 * tokens ao Bison, este módulo resolve, olhando para o contexto ao redor,
 * ambiguidades da sintaxe de Dart que um analisador LALR(1) não resolve com
 * um único token de lookahead:
 *
 *   - palavras contextuais (async, await, get, set, on, late, required, when...)
 *     viram palavras-chave só onde funcionam como tal;
 *   - '<' que abre argumentos de tipo (List<int>, primeiro<T>(...)) vira TLT;
 *   - '?' de tipo anulável (String? nome) vira QT;
 *   - '(' que abre os parâmetros de uma função anônima vira LLP;
 *   - '(' que abre um tipo record ((int, String) f()) vira RLP;
 *   - '{' que abre um literal de Set/Map (e não um bloco) vira LBL;
 *   - switch usado como expressão vira SWITCH_E; const em expressão, CONST_E;
 *   - o ':' que fecha um "case" vira CASE_COLON; "rotulo:" vira LABEL;
 *   - anotações (@override), imports e "new" são descartados.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "parser.tab.h"
#include "tokens.h"

Tok *toks = NULL;
int ntoks = 0;
static int captoks = 0;
static int pos = 0;
const char *arquivo_atual = "entrada";
int linha_atual = 1;

void tokens_reset(void) { ntoks = 0; pos = 0; }

static int tem_texto(int t) {
    return t == ID || t == INT_LIT || t == DBL_LIT || t == STRING || t == COMPOUND;
}

void tokens_add(int t, const char *s, int line) {
    if (ntoks == captoks) {
        captoks = captoks ? captoks * 2 : 1024;
        toks = realloc(toks, captoks * sizeof(Tok));
    }
    toks[ntoks].t = t;
    toks[ntoks].s = (tem_texto(t) && s) ? strdup(s) : NULL;
    toks[ntoks].line = line;
    ntoks++;
}

int yylex(void) {
    extern YYSTYPE yylval;
    if (pos >= ntoks) return 0;
    linha_atual = toks[pos].line;
    yylval.s = toks[pos].s;
    return toks[pos++].t;
}

/* ---------------- utilitários ---------------- */

#define T(i) ((i) >= 0 && (i) < ntoks ? toks[i].t : 0)
static int eh_id(int i, const char *s) { return T(i) == ID && toks[i].s && !strcmp(toks[i].s, s); }

static void apagar(int i) { toks[i].t = -1; }

static void compactar(void) {
    int j = 0;
    for (int i = 0; i < ntoks; i++) if (toks[i].t != -1) toks[j++] = toks[i];
    ntoks = j;
}

static void inserir(int i, int t) {    /* insere um token antes da posição i */
    tokens_add(0, NULL, 0);
    memmove(&toks[i + 1], &toks[i], (ntoks - 1 - i) * sizeof(Tok));
    toks[i].t = t; toks[i].s = NULL; toks[i].line = toks[i + 1].line;
}

static int abre(int t) { return t == '(' || t == '[' || t == '{' || t == LLP || t == RLP || t == LBL; }
static int fecha(int t) { return t == ')' || t == ']' || t == '}'; }

static int *par = NULL;   /* par[i] = índice do delimitador correspondente */

static void calcular_pares(void) {
    par = realloc(par, (ntoks + 1) * sizeof(int));
    int *pilha = malloc((ntoks + 1) * sizeof(int)), topo = 0;
    for (int i = 0; i < ntoks; i++) {
        par[i] = -1;
        if (abre(T(i))) pilha[topo++] = i;
        else if (fecha(T(i)) && topo) { int a = pilha[--topo]; par[a] = i; par[i] = a; }
    }
    free(pilha);
}

/* Tokens depois dos quais começa uma expressão */
static int antes_de_expr(int t) {
    switch (t) {
    case '=': case '(': case ',': case '[': case ':': case RETURN: case ARROW: case '?':
    case QQ: case COMPOUND: case AND: case OR: case '!': case EQ: case NE: case LE: case GE:
    case '<': case '>': case '+': case '-': case '*': case '/': case '%': case IDIV:
    case YIELD: case AWAIT: case THROW: case IN: case SPREAD: case QSPREAD: case CASE:
    case WHEN: case LBL: case LLP: case '&': case '|': case '^': case SHL: case SHR: case '~':
        return 1;
    }
    return 0;
}

/* Tokens depois dos quais começa uma declaração (tipo seguido de nome) */
static int antes_de_decl(int t) {
    switch (t) {
    case 0: case ';': case '{': case '}': case FINAL: case CONST: case STATIC: case LATE:
    case '(': case ',': case REQUIRED: case COVARIANT: case TLT: case CASE_COLON: case LBL:
        return 1;
    }
    return 0;
}

/* O token inicia uma expressão? */
static int inicia_expr(int t) {
    switch (t) {
    case ID: case INT_LIT: case DBL_LIT: case STRING: case '(': case '[': case '{': case THIS:
    case SUPER: case TRUE: case FALSE: case NUL: case '-': case '!': case CONST: case '<':
    case INC: case DEC: case '~': case FOR: case SWITCH: case THROW: case FUNCTION:
        return 1;
    }
    return 0;
}

/* ---------------- etapa 1: descartar anotações, imports e "new" ---------------- */

static void descartar(void) {
    for (int i = 0; i < ntoks; i++) {
        if (T(i) == '@' && T(i + 1) == ID) {
            int j = i + 1;
            apagar(i); apagar(j);
            while (T(j + 1) == '.' && T(j + 2) == ID) { apagar(j + 1); apagar(j + 2); j += 2; }
            if (T(j + 1) == '(') {           /* @Anotacao(args) */
                int prof = 0, k = j + 1;
                do { if (T(k) == '(') prof++; else if (T(k) == ')') prof--; apagar(k); k++; }
                while (prof > 0 && k < ntoks);
            }
        } else if ((eh_id(i, "import") || eh_id(i, "export") || eh_id(i, "library") ||
                    eh_id(i, "part")) &&
                   (i == 0 || T(i - 1) == ';' || T(i - 1) == '}' || T(i - 1) == -1)) {
            int k = i;
            while (k < ntoks && T(k) != ';') apagar(k++);
            if (k < ntoks) apagar(k);
        } else if (T(i) == NEW) apagar(i);
    }
    compactar();
}

/* ---------------- etapa 2: palavras contextuais ---------------- */

static int inicio_membro(int i) {     /* posição i começa um membro/declaração? */
    int p = T(i - 1);
    return p == 0 || p == ';' || p == '{' || p == '}' || p == STATIC || p == LATE ||
           p == FACTORY || p == ABSTRACT || p == COVARIANT || p == SEALED;
}

static void contextuais(void) {
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != ID) continue;
        const char *s = toks[i].s;
        int p = T(i - 1), n = T(i + 1), n2 = T(i + 2);

        if (!strcmp(s, "async") && p == ')' && n == '*') { toks[i].t = ASYNC_STAR; apagar(i + 1); }
        else if (!strcmp(s, "async") && p == ')' && (n == '{' || n == ARROW)) toks[i].t = ASYNC;
        else if (!strcmp(s, "sync") && p == ')' && n == '*') { toks[i].t = SYNC_STAR; apagar(i + 1); }
        else if (!strcmp(s, "await") && p != '.' && (inicia_expr(n) || n == AWAIT)) toks[i].t = AWAIT;
        else if (!strcmp(s, "yield") && p != '.' && (inicia_expr(n) || n == '*') &&
                 (p == ';' || p == '{' || p == '}' || p == ')' || p == ELSE || p == CASE_COLON))
            toks[i].t = YIELD;
        else if (!strcmp(s, "get") && n == ID && (n2 == ARROW || n2 == '{' || n2 == ';' || n2 == ASYNC ||
                 (n2 == ID && toks[i + 2].s && !strcmp(toks[i + 2].s, "async"))))
            toks[i].t = GET;
        else if (!strcmp(s, "set") && n == ID && n2 == '(' &&
                 (inicio_membro(i) || p == ID || p == '>' || p == VOID))
            toks[i].t = SET;
        else if (!strcmp(s, "operator") && (n == '+' || n == '-' || n == '*' || n == '/' || n == EQ ||
                 n == '[' || n == '<' || n == '>' || n == '~' || n == '%' || n == IDIV || n == LE ||
                 n == GE || n == '|' || n == '&' || n == '^' || n == SHL || n == SHR))
            toks[i].t = OPERATOR;
        else if (!strcmp(s, "on") && n == ID && (p == '}' || T(i - 2) == MIXIN || T(i - 2) == EXTENSION || p == EXTENSION))
            toks[i].t = ON;
        else if (!strcmp(s, "late") && (n == FINAL || n == VAR || n == ID) && inicio_membro(i)) toks[i].t = LATE;
        else if (!strcmp(s, "required") && (n == ID || n == THIS || n == SUPER || n == FUNCTION || n == VOID) &&
                 (p == '{' || p == ','))
            toks[i].t = REQUIRED;
        else if (!strcmp(s, "covariant") && n == ID && (p == '(' || p == ',' || p == '{' || inicio_membro(i)))
            toks[i].t = COVARIANT;
        else if (!strcmp(s, "factory") && n == ID && inicio_membro(i)) toks[i].t = FACTORY;
        else if (!strcmp(s, "static") && inicio_membro(i) &&
                 (n == ID || n == FINAL || n == CONST || n == VAR || n == VOID || n == FUNCTION || n == LATE ||
                  n == ID))
            toks[i].t = STATIC;
        else if ((!strcmp(s, "abstract") || !strcmp(s, "sealed") || !strcmp(s, "base") ||
                  !strcmp(s, "interface")) &&
                 (n == CLASS || n == ID || n == MIXIN || n == FINAL) && inicio_membro(i) &&
                 (n == CLASS || (n == ID && (eh_id(i + 1, "class") || eh_id(i + 1, "base") || eh_id(i + 1, "mixin") ||
                                             eh_id(i + 1, "interface"))) || n == FINAL || n == MIXIN))
            toks[i].t = !strcmp(s, "sealed") ? SEALED : ABSTRACT;   /* base/interface: tratados como abstract */
        else if (!strcmp(s, "mixin") && (n == ID || n == CLASS) && inicio_membro(i)) toks[i].t = MIXIN;
        else if (!strcmp(s, "extension") && n == ID && inicio_membro(i)) toks[i].t = EXTENSION;
        else if (!strcmp(s, "typedef") && n == ID && inicio_membro(i)) toks[i].t = TYPEDEF;
        else if (!strcmp(s, "implements") && n == ID) toks[i].t = IMPLEMENTS;
        else if (!strcmp(s, "as") && (n == ID || n == FUNCTION || n == VOID || n == '(') &&
                 (p == ID || p == ')' || p == ']' || p == '>' || p == THIS || p == STRING || p == NUL))
            toks[i].t = AS;
        else if (!strcmp(s, "when") && inicia_expr(n) &&
                 (p == ID || p == ')' || p == '}' || p == ']' || p == STRING || p == INT_LIT ||
                  p == DBL_LIT || p == NUL || p == TRUE || p == FALSE))
            toks[i].t = WHEN;
        else if (!strcmp(s, "external") && inicio_membro(i)) apagar(i);
    }
    compactar();
}

/* ---------------- etapa 3: ':' que fecha um case ---------------- */

static void marcar_case_colon(void) {
    int prof = 0, pendente = -1;
    for (int i = 0; i < ntoks; i++) {
        int t = T(i);
        if (abre(t)) prof++;
        else if (fecha(t)) { prof--; if (pendente > prof) pendente = -1; }
        else if (t == CASE || (t == DEFAULT && T(i + 1) == ':')) pendente = prof;
        else if (t == ':' && pendente == prof) { toks[i].t = CASE_COLON; pendente = -1; }
    }
}

/* ---------------- etapa 4: switch como expressão ---------------- */

static void marcar_switch_expr(void) {
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != SWITCH) continue;
        int p = T(i - 1);
        if (!(p == 0 || p == ';' || p == '{' || p == '}' || p == CASE_COLON || p == ')' ||
              p == ELSE || p == DO || p == LABEL))
            toks[i].t = SWITCH_E;
    }
}

/* ---------------- etapa 5: '<' de argumentos de tipo ---------------- */

static int fecha_tipo(int i) {   /* devolve o índice do '>' que fecha o '<' em i, ou -1 */
    int prof = 1;
    for (int j = i + 1; j < ntoks; j++) {
        int t = T(j);
        if (t == '<' || t == TLT) prof++;
        else if (t == '>') { if (--prof == 0) return j; }
        else if (t == SHR) {
            /* >> fecha dois níveis: divide em dois '>' */
            toks[j].t = '>';
            inserir(j + 1, '>');
            if (--prof == 0) return j;
        } else if (t == ID || t == ',' || t == '?' || t == QT || t == FUNCTION || t == VOID || t == EXTENDS ||
                   t == REQUIRED) {
            continue;
        } else if (t == '(' || t == ')' || t == '{' || t == '}' || t == RLP) {
            /* só dentro de tipos função/record: Function(int), (int, int) */
            if (t == '(' && !(T(j - 1) == FUNCTION || T(j - 1) == '<' || T(j - 1) == ',' || T(j - 1) == TLT))
                return -1;
            continue;
        } else return -1;
    }
    return -1;
}

static void marcar_tlt(void) {
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != '<') continue;
        int p = T(i - 1);
        int literal = antes_de_expr(p) || p == CONST || p == CONST_E || p == 0;
        if (!(p == ID || p == FUNCTION || literal)) continue;
        int salvo = ntoks;
        int j = fecha_tipo(i);
        if (j < 0) { (void)salvo; continue; }
        int d = T(j + 1);
        if (d == INT_LIT || d == DBL_LIT || d == STRING || d == '-' || d == '!') continue;
        if (literal && !(d == '[' || d == '{')) continue;
        toks[i].t = TLT;
    }
}

/* abertura do TLT correspondente ao '>' em j (ou -1) */
static int abre_tipo(int j) {
    int prof = 0;
    for (int k = j; k >= 0; k--) {
        if (T(k) == '>') prof++;
        else if (T(k) == TLT) { if (--prof == 0) return k; }
        else if (T(k) == '<') return -1;
    }
    return -1;
}

/* ---------------- etapa 6: tipo record ---------------- */

static int conteudo_de_tipo(int a, int b) {
    for (int k = a + 1; k < b; k++) {
        int t = T(k);
        if (!(t == ID || t == ',' || t == '{' || t == '}' || t == '?' || t == QT || t == TLT ||
              t == '>' || t == FUNCTION || t == '(' || t == ')' || t == VOID || t == REQUIRED || t == RLP))
            return 0;
    }
    return 1;
}

static void marcar_rlp(void) {
    calcular_pares();
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != '(' || par[i] < 0) continue;
        int j = par[i], p = T(i - 1);
        int ok_antes = (antes_de_decl(p) && p != CASE_COLON) ||
                       (p == '=' && T(i - 2) == ID && T(i - 3) == TYPEDEF);
        if (!ok_antes) continue;
        int depois = (T(j + 1) == ID && (T(j + 2) == '(' || T(j + 2) == '=' || T(j + 2) == ';' ||
                       T(j + 2) == ',' || T(j + 2) == ')' || T(j + 2) == IN || T(j + 2) == GET ||
                       T(j + 2) == TLT || T(j + 2) == '}')) ||
                     (T(j + 1) == '?' && T(j + 2) == ID) ||
                     (p == '=' && T(j + 1) == ';');
        if (!depois || !conteudo_de_tipo(i, j)) continue;
        if (j == i + 1) continue;
        toks[i].t = RLP;
    }
}

/* ---------------- etapa 7: '?' de tipo anulável ---------------- */

static void marcar_qt(void) {
    calcular_pares();
    /* dentro de argumentos de tipo, todo '?' é de tipo anulável */
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != TLT) continue;
        int prof = 1;
        for (int j = i + 1; j < ntoks && prof > 0; j++) {
            if (T(j) == TLT) prof++;
            else if (T(j) == '>') prof--;
            else if (T(j) == '?') toks[j].t = QT;
        }
    }
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != '?') continue;
        int p = i - 1, inicio = -1;
        if (T(p) == ID) inicio = p;
        else if (T(p) == '>') { int o = abre_tipo(p); if (o > 0) inicio = o - 1; }
        else if (T(p) == ')' && par[p] >= 0) {
            int a = par[p];
            if (T(a) == RLP) inicio = a;
            else if (T(a - 1) == FUNCTION) {
                int f = a - 1;
                if (T(f - 1) == ID || T(f - 1) == VOID) inicio = f - 1;
                else if (T(f - 1) == '>') { int o = abre_tipo(f - 1); if (o > 0) inicio = o - 1; }
                else inicio = f;
            }
        } else if (T(p) == FUNCTION) inicio = p;
        if (inicio < 0) continue;
        if (T(inicio - 1) == '.' || T(inicio - 1) == QDOT) continue;
        if (!antes_de_decl(T(inicio - 1))) continue;
        int n = T(i + 1), n2 = T(i + 2);
        if (!(n == ID || n == FUNCTION)) continue;
        if (n == FUNCTION) { toks[i].t = QT; continue; }
        int ok = n2 == '=' || n2 == ';' || n2 == ',' || n2 == ')' || n2 == IN || n2 == '}' ||
                 n2 == ']' || n2 == '(' || n2 == ARROW || n2 == '{' || n2 == TLT;
        if (!ok) continue;
        if ((n2 == '(' || n2 == ARROW || n2 == '{' || n2 == TLT) &&
            (T(inicio - 1) == '(' || T(inicio - 1) == ','))
            continue;
        toks[i].t = QT;
    }
}

/* ---------------- etapa 8: const em expressão ---------------- */

static void marcar_const_expr(void) {
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != CONST) continue;
        int p = T(i - 1);
        if (antes_de_expr(p) && !(p == '(' && T(i - 2) == FOR)) toks[i].t = CONST_E;
    }
}

/* ---------------- etapa 9: '(' de função anônima ---------------- */

static int inicio_de_braco(int i);

static void marcar_llp(void) {
    calcular_pares();
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != '(' || par[i] < 0) continue;
        int j = par[i], p = T(i - 1), d = T(j + 1);
        if (!antes_de_expr(p) || p == CASE) continue;
        if (T(i - 2) == OPERATOR || T(i - 3) == OPERATOR) continue;     /* operator -() */
        if (p == '>' && abre_tipo(i - 1) >= 0) continue;                 /* f<T>(...) */
        if (!(d == ARROW || d == '{' || d == ASYNC || d == ASYNC_STAR || d == SYNC_STAR)) continue;
        if (inicio_de_braco(i)) continue;          /* padrão record num braço de switch */
        toks[i].t = LLP;
    }
}

/* Em "switch (x) { (a, b) => ... }", o '(' no início de um braço é um padrão */
static int inicio_de_braco(int i) {
    int p = i - 1;
    if (T(p) != '{' && T(p) != ',') return 0;
    /* sobe até o '{' que contém i */
    int prof = 0, k;
    for (k = p; k >= 0; k--) {
        if (fecha(T(k))) prof++;
        else if (abre(T(k))) { if (prof == 0) break; prof--; }
    }
    if (k < 0 || T(k) != '{') return 0;
    /* esse '{' vem de switch (...) ? */
    if (T(k - 1) != ')' || par[k - 1] < 0) return 0;
    return T(par[k - 1] - 1) == SWITCH_E;
}

/* ---------------- etapa 10: '{' de literal Set/Map ---------------- */

static int grupo_de_parametros(int i) {   /* '{' em i parece {required String nome, ...}? */
    int n = T(i + 1), n2 = T(i + 2);
    if (n == REQUIRED || n == THIS || n == SUPER || n == COVARIANT || n == VOID || n == FUNCTION) return 1;
    if (n == ID && (n2 == ID || n2 == TLT || n2 == QT || n2 == FUNCTION)) return 1;
    if (n == RLP) return 1;
    return 0;
}

static void marcar_lbl(void) {
    calcular_pares();
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != '{') continue;
        int p = T(i - 1);
        int lit = 0;
        if (p == '>' && abre_tipo(i - 1) >= 0) {
            int o = abre_tipo(i - 1);
            if (o >= 0 && (antes_de_expr(T(o - 1)) || T(o - 1) == CONST || T(o - 1) == CONST_E || o == 0))
                lit = 1;
        } else if (antes_de_expr(p) || p == CONST || p == CONST_E) lit = 1;
        if (lit && (p == '(' || p == ',' || p == '[') && grupo_de_parametros(i)) lit = 0;
        if (lit && p == '[' ) lit = !grupo_de_parametros(i);
        if (lit) toks[i].t = LBL;
    }
}

/* ---------------- etapa 11: rótulos ---------------- */

static void marcar_rotulos(void) {
    for (int i = 0; i < ntoks; i++) {
        if (T(i) != ID || T(i + 1) != ':') continue;
        int p = T(i - 1), d = T(i + 2);
        if (!(p == 0 || p == ';' || p == '{' || p == '}' || p == CASE_COLON)) continue;
        if (!(d == FOR || d == WHILE || d == DO || d == '{' || d == SWITCH)) continue;
        toks[i].t = LABEL;
        apagar(i + 1);
    }
    compactar();
}

void tokens_preprocessar(void) {
    descartar();
    contextuais();
    marcar_case_colon();
    marcar_switch_expr();
    marcar_tlt();
    marcar_rlp();
    marcar_qt();
    marcar_const_expr();
    marcar_llp();
    marcar_lbl();
    marcar_rotulos();
    pos = 0;
}

void tokens_imprimir(void) {
    for (int i = 0; i < ntoks; i++)
        printf("%4d  %-12s %s\n", toks[i].line, nome_token(toks[i].t), toks[i].s ? toks[i].s : "");
}
