/* codegen.c - geração de código Python a partir da AST
 *
 * Percorre a árvore montada pelo parser e escreve o programa Python
 * equivalente. O código gerado importa dart_rt.py, a biblioteca de suporte
 * que reproduz a semântica de Dart onde o Python é diferente.
 *
 * Organização:
 *   1. utilitários (texto, nomes)
 *   2. tabelas: escopos, variáveis, classes e seus membros
 *   3. expressões      (expr)
 *   4. padrões Dart 3  (padrao_cond / padrao_atribuir)
 *   5. comandos        (comando)
 *   6. funções, classes e enums
 *   7. programa
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <ctype.h>
#include "ast.h"
#include "codegen.h"
#include "tokens.h"
#include "parser.tab.h"

int yyparse(void);

/* ============================================================
 * 1. Utilitários
 * ============================================================ */

typedef struct { char *b; size_t n, cap; } SB;

static void sb_add(SB *sb, const char *s) {
    size_t l = strlen(s);
    if (sb->n + l + 1 > sb->cap) {
        sb->cap = (sb->n + l + 1) * 2 + 64;
        sb->b = realloc(sb->b, sb->cap);
    }
    memcpy(sb->b + sb->n, s, l + 1);
    sb->n += l;
}

static char *fmt(const char *f, ...) {
    va_list ap; va_start(ap, f);
    int n = vsnprintf(NULL, 0, f, ap); va_end(ap);
    char *s = malloc(n + 1);
    va_start(ap, f); vsnprintf(s, n + 1, f, ap); va_end(ap);
    return s;
}

static char *dup(const char *s) { return s ? strdup(s) : NULL; }
static int igual(const char *a, const char *b) { return a && b && !strcmp(a, b); }

static SB *cur;                   /* buffer onde as linhas estão sendo escritas */
static SB modulo_saida;
static int ind_stmt = 0;          /* indentação do comando atual (para içar defs) */
static int temp_n = 0;

static void linha(int ind, const char *f, ...) {
    for (int i = 0; i < ind; i++) sb_add(cur, "    ");
    va_list ap; va_start(ap, f);
    int n = vsnprintf(NULL, 0, f, ap); va_end(ap);
    char *s = malloc(n + 1);
    va_start(ap, f); vsnprintf(s, n + 1, f, ap); va_end(ap);
    sb_add(cur, s); sb_add(cur, "\n");
    free(s);
}

static void erro(Node *n, const char *msg) {
    fprintf(stderr, "%s:%d: erro de tradução: %s\n", arquivo_atual, n ? n->line : 0, msg);
    exit(1);
}

static char *temp(const char *pref) { return fmt("_%s%d", pref, ++temp_n); }

/* Nomes de Dart que não podem ser usados como estão em Python */
static const char *reservados[] = {
    "and", "as", "assert", "async", "await", "class", "def", "del", "elif", "except", "from",
    "global", "import", "is", "lambda", "nonlocal", "not", "or", "pass", "raise", "try", "with",
    "yield", "None", "True", "False", "self", "cls",
    /* nomes do Python e da biblioteca de suporte usados no código gerado */
    "len", "range", "isinstance", "float", "int", "str", "list", "dict", "set", "tuple", "type",
    "super", "getattr", "setattr", "object", "property", "staticmethod", "classmethod",
    "dstr", "eq", "at", "nn", "dbl", "idiv", "mod", "div", "is_", "raise_", "dart_exc", "dc",
    "Record", "DartObject", "DartEnum", "DartSet", "Late", "StackTrace", "run_main",
    "dart_async", "sync_gen", "async_gen", "const_list", "const_map", "const_set", "const_obj",
    "no_match", "rec_shape", "set_attr", "set_item", "inc_attr", "inc_item", "identical",
    "assert_", "hash_all", "math", "sys", "Exception", "TypeError", "AssertionError", "Error",
    NULL
};

static char *nome_py(const char *n) {
    if (!n) return NULL;
    for (int i = 0; reservados[i]; i++) if (!strcmp(n, reservados[i])) return fmt("%s_", n);
    SB sb = {0};
    sb_add(&sb, "");
    for (const char *p = n; *p; p++) {
        if (*p == '$') sb_add(&sb, "S_");
        else { char t[2] = { *p, 0 }; sb_add(&sb, t); }
    }
    return sb.b;
}

/* ============================================================
 * 2. Tabelas
 * ============================================================ */

typedef struct Nomes { char **v; int n, cap; } Nomes;
static int tem(Nomes *ns, const char *s) {
    for (int i = 0; i < ns->n; i++) if (!strcmp(ns->v[i], s)) return 1;
    return 0;
}
static void poe(Nomes *ns, const char *s) {
    if (tem(ns, s)) return;
    if (ns->n == ns->cap) { ns->cap = ns->cap ? ns->cap * 2 : 8; ns->v = realloc(ns->v, ns->cap * sizeof(char *)); }
    ns->v[ns->n++] = strdup(s);
}

typedef enum { V_LOCAL, V_FUNC, V_CLASSE, V_TYPEDEF } VKind;

struct Func;
typedef struct Var {
    char *dart, *py;
    VKind k;
    Node *tipo;              /* tipo declarado (para double e interpolação) */
    struct Func *dono;
    struct Var *prox;
} Var;

typedef struct Escopo {
    Var *vars;
    struct Escopo *pai;
    struct Func *fn;
} Escopo;

typedef struct Laco {
    Node *atualizacao;        /* for geral: roda antes de continue */
    Node *cond_do;            /* do-while: testa antes de continue */
    char *rotulo;             /* rótulo do laço (break rotulo) */
    char *flag_break;         /* variável usada para "break rotulo" */
    int eh_switch;
    Nomes vars_laco;          /* variáveis do laço (closures capturam por volta) */
} Laco;

struct Classe;
typedef struct Func {
    struct Func *pai;
    int modulo;
    Nomes nonlocais, globais, nomes_py;
    struct Classe *classe;    /* método de classe? */
    int estatico;
    Laco lacos[64];
    int n_lacos;
    int eh_async_gen;
    Node *tparams;            /* parâmetros de tipo da função (genéricos) */
    Node *params;             /* parâmetros (para reificar T pelo argumento) */
} Func;

typedef enum { M_CAMPO, M_METODO, M_GETTER, M_SETTER } MKind;
typedef struct Membro {
    char *nome;
    MKind k;
    int estatico;
    Node *tipo;
    struct Membro *prox;
} Membro;

typedef struct Classe {
    Node *tparams;            /* parâmetros de tipo da classe */
    char *nome;
    char *super_;
    Nomes mixins;
    Node *no;
    Membro *membros;
    int eh_enum;
    int excecao;              /* implements Exception / extends Error */
    struct Classe *prox;
} Classe;

static Classe *classes = NULL;
static Nomes funcoes_async;          /* nomes de funções/métodos async (await direto) */
static Escopo *esc = NULL;          /* escopo atual */
static Func *fn = NULL;             /* função atual */
static Func modulo_fn;
static Nomes typedefs_funcao;       /* typedefs de tipos função */
static int em_const = 0;            /* dentro de um contexto const */
static char *cascata_alvo = NULL;   /* nome temporário do alvo de uma cascata */

static Classe *achar_classe(const char *nome) {
    for (Classe *c = classes; c; c = c->prox) if (igual(c->nome, nome)) return c;
    return NULL;
}

static Membro *membro_de(Classe *c, const char *nome) {
    for (int prof = 0; c && prof < 32; prof++) {
        for (Membro *m = c->membros; m; m = m->prox) if (igual(m->nome, nome)) return m;
        for (int i = 0; i < c->mixins.n; i++) {
            Classe *mx = achar_classe(c->mixins.v[i]);
            if (mx) for (Membro *m = mx->membros; m; m = m->prox) if (igual(m->nome, nome)) return m;
        }
        c = c->super_ ? achar_classe(c->super_) : NULL;
    }
    return NULL;
}

static void novo_membro(Classe *c, const char *nome, MKind k, int estatico, Node *tipo) {
    Membro *m = calloc(1, sizeof(Membro));
    m->nome = dup(nome); m->k = k; m->estatico = estatico; m->tipo = tipo;
    m->prox = c->membros; c->membros = m;
}

static void abre_escopo(void) {
    Escopo *e = calloc(1, sizeof(Escopo));
    e->pai = esc; e->fn = fn;
    esc = e;
}
static void fecha_escopo(void) { esc = esc->pai; }

static Var *achar_var(const char *dart) {
    for (Escopo *e = esc; e; e = e->pai)
        for (Var *v = e->vars; v; v = v->prox) if (igual(v->dart, dart)) return v;
    return NULL;
}

/* Variável visível de fora da função atual (ou de um bloco externo)? */
static int visivel(const char *dart) { return achar_var(dart) != NULL; }

static char *nome_livre(const char *base) {
    char *b = nome_py(base);
    if (!tem(&fn->nomes_py, b) && !(fn != &modulo_fn && tem(&modulo_fn.nomes_py, b))) return b;
    for (int i = 2;; i++) {
        char *c = fmt("%s_%d", b, i);
        if (!tem(&fn->nomes_py, c) && !tem(&modulo_fn.nomes_py, c)) return c;
    }
}

/* Declara uma variável local. Se o nome já é visível (sombreamento), usa outro
   nome em Python, porque em Python o escopo é a função e não o bloco. */
static Var *declarar(const char *dart, Node *tipo, VKind k, int renomear) {
    Var *v = calloc(1, sizeof(Var));
    v->dart = dup(dart);
    v->py = (renomear && visivel(dart)) ? nome_livre(dart) : nome_py(dart);
    if (renomear && !visivel(dart) && fn != &modulo_fn && tem(&fn->nomes_py, v->py) == 0 &&
        tem(&modulo_fn.nomes_py, v->py))
        v->py = nome_livre(dart);
    v->k = k; v->tipo = tipo; v->dono = fn;
    v->prox = esc->vars; esc->vars = v;
    poe(&fn->nomes_py, v->py);
    return v;
}

static const char *tipo_nome(Node *t) { return (t && t->k == N_TYPE) ? t->s : NULL; }
static int tipo_eh(Node *t, const char *nome) { return t && t->k == N_TYPE && igual(t->s, nome) && !t->flag; }

/* ============================================================
 * 3. Expressões
 * ============================================================ */

/* precedência das expressões Python geradas */
enum {
    PR_LAMBDA = 0, PR_TERN, PR_OR, PR_AND, PR_NOT, PR_COMP, PR_BOR, PR_BXOR, PR_BAND, PR_SHIFT,
    PR_SOMA, PR_MULT, PR_UNARIO, PR_AWAIT, PR_POS, PR_ATOMO
};

typedef struct { char *s; int p; } Ex;
static Ex ex(char *s, int p) { Ex e = { s, p }; return e; }
static char *par(Ex e, int minimo) { return e.p < minimo ? fmt("(%s)", e.s) : e.s; }

static Ex expr(Node *n);
static char *e_s(Node *n) { return expr(n).s; }
static void comando(Node *n, int ind);
static void corpo_bloco(Node *n, int ind);
static void gerar_funcao(Node *f, int ind, Classe *classe, const char *nome_forcado);
static char *padrao_cond(Node *p, const char *subj, int decl);
static void padrao_atribuir(Node *p, const char *subj, int ind);
static char *lambda_def(Node *n);
static char *tparam_expr(const char *nome);

/* Membros da biblioteca padrão de Dart tratados por dart_rt (dc.<nome>) */
static const char *core_getters[] = {
    "length", "isEmpty", "isNotEmpty", "first", "last", "single", "iterator", "keys", "values",
    "entries", "reversed", "isEven", "isOdd", "isNaN", "isInfinite", "isFinite", "isNegative",
    "hashCode", "runtimeType", "codeUnits", "runes", "bitLength", "sign", NULL
};
static const char *core_metodos[] = {
    "toString", "toUpperCase", "toLowerCase", "trim", "trimLeft", "trimRight", "split",
    "substring", "contains", "startsWith", "endsWith", "indexOf", "lastIndexOf", "replaceAll",
    "replaceFirst", "padLeft", "padRight", "codeUnitAt", "compareTo", "abs", "round", "floor",
    "ceil", "truncate", "roundToDouble", "floorToDouble", "toInt", "toDouble", "toStringAsFixed",
    "toStringAsPrecision", "toRadixString", "clamp", "remainder", "gcd", "add", "addAll",
    "insert", "remove", "removeAt", "removeLast", "removeWhere", "retainWhere", "clear", "sort",
    "sublist", "fillRange", "map", "where", "expand", "whereType", "fold", "reduce", "every",
    "any", "join", "forEach", "firstWhere", "lastWhere", "elementAt", "toList", "toSet", "take",
    "skip", "takeWhile", "skipWhile", "followedBy", "cast", "asMap", "containsKey",
    "containsValue", "update", "putIfAbsent", "call", NULL
};
static int na_lista(const char **l, const char *s) {
    for (int i = 0; l[i]; i++) if (!strcmp(l[i], s)) return 1;
    return 0;
}

/* Tipos e funções da biblioteca de Dart com nome diferente em dart_rt */
static const char *nome_core(const char *s) {
    if (igual(s, "Exception")) return "DException";
    if (igual(s, "TypeError")) return "DTypeError";
    if (igual(s, "AssertionError")) return "DAssertionError";
    if (igual(s, "Object")) return "DObject";
    return NULL;
}

static const char *tipos_core[] = {
    "int", "double", "num", "String", "bool", "Null", "Object", "dynamic", "Function", "List",
    "Map", "Set", "Iterable", "Record", "Exception", "Error", "Type", "Future", "Stream",
    "Comparable", "void", "FutureOr", NULL
};

/* nome de tipo para is_() */
static char *tipo_para_is(Node *t) {
    if (!t) return strdup("'dynamic'");
    if (t->k == N_FTYPE) return strdup("'Function'");
    if (t->k == N_RTYPE) return strdup("'Record'");
    const char *s = t->s;
    char *tp = tparam_expr(s);
    if (tp) return tp;
    if (tem(&typedefs_funcao, s)) return strdup("'Function'");
    Classe *c = achar_classe(s);
    if (c) return strdup(c->nome);
    if (na_lista(tipos_core, s)) {
        if (t->n && (igual(s, "List") || igual(s, "Iterable"))) return fmt("'%s<%s>'", s, t->c[0]->s ? t->c[0]->s : "dynamic");
        return fmt("'%s'", igual(s, "FutureOr") ? "dynamic" : s);
    }
    /* exceções e classes da biblioteca de suporte */
    const char *nc = nome_core(s);
    if (nc) return strdup(nc);
    return fmt("'%s'", s);
}

static int eh_literal_simples(Node *n) {
    return n->k == N_INT || n->k == N_DOUBLE || n->k == N_STRING || n->k == N_BOOL ||
           n->k == N_NULL || (n->k == N_UNOP && igual(n->s, "-") && (n->c[0]->k == N_INT || n->c[0]->k == N_DOUBLE));
}

static int eh_zero(Node *n) {
    return (n->k == N_INT && igual(n->s, "0")) || (n->k == N_DOUBLE && atof(n->s) == 0.0);
}

/* ---------- strings ---------- */

static Node *analisar_texto(const char *texto, int linha_);

static char *escape_py(const char *s, size_t a, size_t b, int fstring, char q) {
    /* converte o trecho [a, b) do corpo de uma string Dart para Python */
    SB sb = {0};
    sb_add(&sb, "");
    for (size_t i = a; i < b; i++) {
        char c = s[i];
        if (c == '\\' && i + 1 < b) {
            char d = s[i + 1];
            if (d == '$') { sb_add(&sb, "$"); i++; continue; }
            if (d == 'u' && i + 2 < b && s[i + 2] == '{') {
                size_t j = i + 3; while (j < b && s[j] != '}') j++;
                char hex[16] = {0}; size_t l = j - (i + 3); if (l > 8) l = 8;
                memcpy(hex, s + i + 3, l);
                char *u = fmt("\\U%08lx", strtol(hex, NULL, 16));
                sb_add(&sb, u);
                i = j; continue;
            }
            if (strchr("ntrbfv\\'\"x0u", d)) { char t[3] = { c, d, 0 }; sb_add(&sb, t); i++; continue; }
            char t[2] = { d, 0 }; sb_add(&sb, t); i++;       /* \q -> q, como em Dart */
            continue;
        }
        if (fstring && (c == '{' || c == '}')) { char t[3] = { c, c, 0 }; sb_add(&sb, t); continue; }
        if (c == '\n' && q) { sb_add(&sb, "\\n"); continue; }
        char t[2] = { c, 0 }; sb_add(&sb, t);
    }
    return sb.b;
}

static int tipo_texto_direto(Node *e) {
    /* a interpolação pode usar {x} sem dstr()? (texto, int ou objeto de classe) */
    if (e->k == N_STRING || e->k == N_STRCAT || e->k == N_INT) return 1;
    Node *t = NULL;
    if (e->k == N_ID) {
        Var *v = achar_var(e->s);
        if (v && v->k == V_LOCAL && v->dono != &modulo_fn) t = v->tipo;
        else {
            Func *f = fn;
            while (f && !f->classe && f->pai) f = f->pai;
            Membro *m = (f && f->classe) ? membro_de(f->classe, e->s) : NULL;
            t = m ? m->tipo : v ? v->tipo : NULL;
        }
    } else if (e->k == N_MEMBER && e->c[0]->k == N_THIS) {
        Func *f = fn;
        while (f && !f->classe && f->pai) f = f->pai;
        Membro *m = (f && f->classe) ? membro_de(f->classe, e->s) : NULL;
        t = m ? m->tipo : NULL;
    }
    return t && t->k == N_TYPE && !t->flag && (igual(t->s, "String") || igual(t->s, "int"));
}

static Ex string_py(Node *n) {
    const char *raw = n->s;
    int r = raw[0] == 'r';
    const char *s = raw + r;
    char q = s[0];
    int tripla = strlen(s) >= 6 && s[1] == q && s[2] == q;
    size_t ini = tripla ? 3 : 1, fim = strlen(s) - (tripla ? 3 : 1);

    if (r) {   /* raw string: copia como raw do Python */
        char *corpo = strndup(s + ini, fim - ini);
        return ex(tripla ? fmt("r%c%c%c%s%c%c%c", q, q, q, corpo, q, q, q) : fmt("r%c%s%c", q, corpo, q), PR_ATOMO);
    }
    /* procura interpolações */
    int interp = 0;
    for (size_t i = ini; i < fim; i++) {
        if (s[i] == '\\') { i++; continue; }
        if (s[i] == '$' && i + 1 < fim && (s[i + 1] == '{' || isalpha((unsigned char)s[i + 1]) || s[i + 1] == '_')) { interp = 1; break; }
    }
    SB sb = {0};
    sb_add(&sb, "");
    size_t trecho = ini;
    for (size_t i = ini; i < fim && interp; i++) {
        if (s[i] == '\\') { i++; continue; }
        if (s[i] != '$' || i + 1 >= fim) continue;
        size_t a, b, prox;
        if (s[i + 1] == '{') {
            int prof = 1; size_t j = i + 2;
            for (; j < fim && prof > 0; j++) {
                if (s[j] == '{') prof++;
                else if (s[j] == '}') { if (--prof == 0) break; }
                else if (s[j] == '\'' || s[j] == '"') {   /* pula string aninhada */
                    char qq = s[j]; j++;
                    while (j < fim && s[j] != qq) { if (s[j] == '\\') j++; j++; }
                }
            }
            a = i + 2; b = j; prox = j + 1;
        } else if (isalpha((unsigned char)s[i + 1]) || s[i + 1] == '_') {
            size_t j = i + 1;
            while (j < fim && (isalnum((unsigned char)s[j]) || s[j] == '_')) j++;
            a = i + 1; b = j; prox = j;
        } else continue;
        sb_add(&sb, escape_py(s, trecho, i, 1, q));
        char *dentro = strndup(s + a, b - a);
        Node *e = analisar_texto(dentro, n->line);
        Ex t = expr(e);
        if (tipo_texto_direto(e)) { sb_add(&sb, "{"); sb_add(&sb, t.s); sb_add(&sb, "}"); }
        else { sb_add(&sb, "{dstr("); sb_add(&sb, t.s); sb_add(&sb, ")}"); }
        trecho = prox;
        i = prox - 1;
    }
    sb_add(&sb, escape_py(s, trecho, fim, interp, tripla ? 0 : q));
    if (tripla) return ex(fmt("%s%c%c%c%s%c%c%c", interp ? "f" : "", q, q, q, sb.b, q, q, q), PR_ATOMO);
    return ex(fmt("%s%c%s%c", interp ? "f" : "", q, sb.b, q), PR_ATOMO);
}

/* ---------- argumentos ---------- */

static char *args_py(Node *args) {
    SB sb = {0};
    sb_add(&sb, "");
    int primeiro = 1;
    /* em Python, os posicionais vêm antes dos nomeados */
    for (int passo = 0; passo < 2; passo++)
        for (int i = 0; args && i < args->n; i++) {
            Node *a = args->c[i];
            int nomeado = a->k == N_NAMEDARG;
            if (nomeado != passo) continue;
            if (!primeiro) sb_add(&sb, ", ");
            primeiro = 0;
            if (nomeado) {
                sb_add(&sb, nome_py(a->s)); sb_add(&sb, "=");
                sb_add(&sb, par(expr(a->c[0]), PR_TERN));
            } else sb_add(&sb, par(expr(a), PR_TERN));
        }
    return sb.b;
}

/* ---------- identificadores ---------- */

static Ex id_py(const char *nome) {
    if (nome[0] == '\x01') return ex(strdup(nome + 1), PR_ATOMO);   /* nome interno, sem tradução */
    Var *v = achar_var(nome);
    if (v && v->k == V_LOCAL && v->dono != &modulo_fn) return ex(dup(v->py), PR_ATOMO);
    /* membro implícito (this.x ou Classe.x) dentro de um método */
    Func *f = fn;
    while (f && !f->classe && f->pai) f = f->pai;
    if (f && f->classe && !(v && v->dono != &modulo_fn)) {
        Membro *m = membro_de(f->classe, nome);
        if (m) {
            if (m->estatico) {
                /* o membro estático é da classe onde foi declarado */
                Classe *c = f->classe;
                for (Classe *k = c; k; k = k->super_ ? achar_classe(k->super_) : NULL) {
                    int achou = 0;
                    for (Membro *mm = k->membros; mm; mm = mm->prox) if (mm == m) achou = 1;
                    if (achou) { c = k; break; }
                }
                return ex(fmt("%s.%s", c->nome, nome_py(nome)), PR_POS);
            }
            if (!f->estatico) return ex(fmt("self.%s", nome_py(nome)), PR_POS);
        }
    }
    if (v) return ex(dup(v->py), PR_ATOMO);
    char *tp = tparam_expr(nome);
    if (tp) return ex(tp, PR_POS);
    const char *nc = nome_core(nome);
    if (nc) return ex(dup(nc), PR_ATOMO);
    if (igual(nome, "print") || igual(nome, "identical") || igual(nome, "scheduleMicrotask"))
        return ex(dup(nome), PR_ATOMO);
    return ex(nome_py(nome), PR_ATOMO);
}

/* Parâmetro de tipo usado como valor (genéricos reificados de Dart):
   na função, vem do tipo do argumento; na classe, de self._targs. */
static char *tparam_expr(const char *nome) {
    for (Func *f = fn; f; f = f->pai) {
        for (int i = 0; f->tparams && i < f->tparams->n; i++)
            if (igual(f->tparams->c[i]->s, nome)) {
                for (int j = 0; f->params && j < f->params->n; j++) {
                    Node *p = f->params->c[j];
                    if (p->c[0] && p->c[0]->k == N_TYPE && igual(p->c[0]->s, nome) && !p->c[0]->n) {
                        Var *v = achar_var(p->s);
                        return fmt("runtimeType(%s)", v ? v->py : nome_py(p->s));
                    }
                    if (p->c[0] && p->c[0]->k == N_TYPE && p->c[0]->n == 1 && p->c[0]->c[0]->k == N_TYPE &&
                        igual(p->c[0]->c[0]->s, nome)) {
                        Var *v = achar_var(p->s);
                        return fmt("elem_type(%s)", v ? v->py : nome_py(p->s));
                    }
                }
                return strdup("DartType('dynamic')");
            }
        if (f->classe && f->classe->tparams)
            for (int i = 0; i < f->classe->tparams->n; i++)
                if (igual(f->classe->tparams->c[i]->s, nome))
                    return f->estatico ? strdup("DartType('dynamic')") : fmt("targ(self, '%s')", nome);
    }
    return NULL;
}

/* receptor é uma classe (acesso estático)? */
static Classe *classe_de(Node *n) {
    if (n->k == N_TYPEINST) n = n->c[0];
    if (n->k != N_ID) return NULL;
    Var *v = achar_var(n->s);
    if (v && v->k == V_LOCAL) return NULL;
    return achar_classe(n->s);
}

/* Membros estáticos de tipos da biblioteca padrão: int.parse, double.infinity... */
static char *estatico_core(const char *tipo, const char *membro) {
    if (igual(tipo, "int") || igual(tipo, "double") || igual(tipo, "num") || igual(tipo, "String"))
        return fmt("%s_%s", tipo, membro);
    if (igual(tipo, "Object") && igual(membro, "hash")) return strdup("hash_all");
    if (igual(tipo, "StackTrace") && igual(membro, "current")) return strdup("StackTrace.get_current()");
    return NULL;
}

/* ---------- acesso a membros ---------- */

static Ex membro_py(Node *obj, const char *m, int null_aware) {
    if (obj->k == N_SUPER) return ex(fmt("super().%s", nome_py(m)), PR_POS);
    if (obj->k == N_THIS) return ex(fmt("self.%s", nome_py(m)), PR_POS);
    Classe *c = classe_de(obj);
    if (c) return ex(fmt("%s.%s", c->nome, nome_py(m)), PR_POS);
    if (obj->k == N_ID && !achar_var(obj->s)) {
        char *e = estatico_core(obj->s, m);
        if (e) return ex(e, PR_POS);
    }
    char *alvo, *pre = NULL;
    Ex o = expr(obj);
    if (null_aware) {
        alvo = temp("t");
        pre = fmt("(%s := %s)", alvo, o.s);
    } else alvo = par(o, PR_POS);
    char *r;
    if (na_lista(core_getters, m)) r = fmt("dc.%s(%s)", m, alvo);
    else if (na_lista(core_metodos, m)) r = fmt("dc.tearoff(%s, '%s')", alvo, m);
    else r = fmt("%s.%s", alvo, nome_py(m));
    if (null_aware) return ex(fmt("None if %s is None else %s", pre, r), PR_TERN);
    return ex(r, PR_POS);
}

static char *nomes_tipos(Node *tipos) {
    SB sb = {0};
    sb_add(&sb, "");
    for (int i = 0; tipos && i < tipos->n; i++) {
        Node *t = tipos->c[i];
        if (i) sb_add(&sb, ", ");
        char *tp = t->k == N_TYPE ? tparam_expr(t->s) : NULL;
        sb_add(&sb, tp ? tp : fmt("'%s'", t->k == N_TYPE ? t->s : t->k == N_RTYPE ? "Record" : "Function"));
    }
    return sb.b;
}

static Ex chamada_py(Node *n) {
    Node *f = n->c[0], *args = n->c[1];
    if (f->k == N_TYPEINST && f->c[0]->k == N_ID) {
        Classe *c = classe_de(f->c[0]);
        if (c && c->tparams && !em_const) {
            Node *call = mk2(N_CALL, NULL, f->c[0], args);
            return ex(fmt("com_targs(%s, %s)", e_s(call), nomes_tipos(f->c[1])), PR_POS);
        }
    }
    while (f->k == N_TYPEINST) f = f->c[0];             /* primeiro<int>(...) */
    char *a = args_py(args);

    if (f->k == N_MEMBER) {
        Node *obj = f->c[0];
        const char *m = f->s;
        int na = f->flag;
        if (obj->k == N_SUPER) return ex(fmt("super().%s(%s)", nome_py(m), a), PR_POS);
        if (obj->k == N_THIS) return ex(fmt("self.%s(%s)", nome_py(m), a), PR_POS);
        Classe *c = classe_de(obj);
        if (c) {
            if (em_const) return ex(fmt("const_obj(%s.%s%s%s)", c->nome, nome_py(m), *a ? ", " : "", a), PR_POS);
            return ex(fmt("%s.%s(%s)", c->nome, nome_py(m), a), PR_POS);
        }
        Node *o2 = obj; while (o2->k == N_TYPEINST) o2 = o2->c[0];
        if (o2->k == N_ID && !achar_var(o2->s)) {
            char *e = estatico_core(o2->s, m);
            if (e) return ex(fmt("%s(%s)", e, a), PR_POS);
            const char *nc = nome_core(o2->s);
            if (!achar_classe(o2->s) && (nc || isupper((unsigned char)o2->s[0])))
                return ex(fmt("%s.%s(%s)", nc ? nc : nome_py(o2->s), igual(m, "from") ? "from_" : nome_py(m), a), PR_POS);
        }
        Ex o = expr(obj);
        char *alvo, *pre = NULL;
        if (na) { alvo = temp("t"); pre = fmt("(%s := %s)", alvo, o.s); }
        else alvo = par(o, PR_POS);
        char *r;
        if (na_lista(core_metodos, m)) r = fmt("dc.%s(%s%s%s)", m, alvo, *a ? ", " : "", a);
        else if (na_lista(core_getters, m)) r = fmt("dc.%s(%s)(%s)", m, alvo, a);
        else r = fmt("%s.%s(%s)", alvo, nome_py(m), a);
        if (na) return ex(fmt("None if %s is None else %s", pre, r), PR_TERN);
        return ex(r, PR_POS);
    }
    if (f->k == N_ID) {
        Classe *c = classe_de(f);
        if (c && em_const) return ex(fmt("const_obj(%s%s%s)", c->nome, *a ? ", " : "", a), PR_POS);
        if (!achar_var(f->s) && !c && igual(f->s, "Duration") && em_const)
            return ex(fmt("const_obj(Duration%s%s)", *a ? ", " : "", a), PR_POS);
    }
    return ex(fmt("%s(%s)", par(expr(f), PR_POS), a), PR_POS);
}

/* ---------- coleções ---------- */

static char *iteravel_elem(Node *e);

static int elem_simples(Node *e) { return e->k != N_SPREAD && e->k != N_CIF && e->k != N_CFOR; }

/* Expressão Python que produz os valores de um elemento de coleção */
static char *iteravel_elem(Node *e) {
    switch (e->k) {
    case N_SPREAD:
        return e->flag ? fmt("(%s or ())", e_s(e->c[0])) : e_s(e->c[0]);
    case N_CIF: {
        char *c = par(expr(e->c[0]), PR_OR);
        char *a = elem_simples(e->c[1]) ? fmt("(%s,)", par(expr(e->c[1]), PR_TERN)) : iteravel_elem(e->c[1]);
        char *b = !e->c[2] ? strdup("()") : elem_simples(e->c[2]) ? fmt("(%s,)", par(expr(e->c[2]), PR_TERN))
                                                                  : iteravel_elem(e->c[2]);
        return fmt("(%s if %s else %s)", a, c, b);
    }
    case N_CFOR: {
        if (e->flag) {
            /* for clássico dentro de coleção: só a forma que vira range() */
            Node *ini = e->c[0], *cond = e->c[1], *upd = e->c[3], *b = e->c[2];
            if (!ini || ini->k != N_DECLS || ini->n != 1 || !cond || cond->k != N_BINOP ||
                !upd || upd->n != 1 || cond->c[0]->k != N_ID || !igual(cond->c[0]->s, ini->c[0]->s))
                erro(e, "for clássico dentro de coleção só é suportado na forma for (var i = a; i < b; i++)");
            Node *u = upd->c[0]->c[0];
            int passo = (u->k == N_POSTINC || u->k == N_PREINC) && igual(u->s, "++") ? 1 :
                        (u->k == N_POSTINC || u->k == N_PREINC) ? -1 : 0;
            if (!passo) erro(e, "for clássico dentro de coleção só é suportado com i++ ou i--");
            const char *op = cond->s;
            abre_escopo();
            char *a = e_s(ini->c[0]->c[1]);
            char *lim = par(expr(cond->c[1]), PR_SOMA + 1);
            char *fim = igual(op, "<=") ? fmt("%s + 1", lim) : igual(op, ">=") ? fmt("%s - 1", lim) : lim;
            Var *v = declarar(ini->c[0]->s, ini->c[0]->c[0], V_LOCAL, 1);
            char *rng = passo == 1 ? fmt("range(%s, %s)", a, fim) : fmt("range(%s, %s, -1)", a, fim);
            char *r = elem_simples(b) ? fmt("(%s for %s in %s)", par(expr(b), PR_TERN), v->py, rng)
                                      : fmt("(_v for %s in %s for _v in %s)", v->py, rng, iteravel_elem(b));
            fecha_escopo();
            return r;
        }
        Node *var = e->c[0];
        abre_escopo();
        char *it = e_s(e->c[1]);
        char *alvo;
        if (var->k == N_FORVAR) alvo = declarar(var->s, var->c[0], V_LOCAL, 0)->py;
        else alvo = temp("e");
        char *corpo;
        Node *b = e->c[2];
        char *r;
        if (var->k != N_FORVAR) {
            /* padrão: (inicio, fim) -> desestrutura com um gerador auxiliar */
            Nomes antes = fn->nomes_py;
            (void)antes;
            char *cond = padrao_cond(var, alvo, 1);
            corpo = elem_simples(b) ? fmt("(%s,)", par(expr(b), PR_TERN)) : iteravel_elem(b);
            r = fmt("(_v for %s in %s if %s for _v in %s)", alvo, par(ex(it, PR_POS), PR_OR), cond ? cond : "True", corpo);
        } else if (b->k == N_CIF && !b->c[2] && elem_simples(b->c[1])) {
            r = fmt("(%s for %s in %s if %s)", par(expr(b->c[1]), PR_TERN), alvo, it, par(expr(b->c[0]), PR_OR));
        } else if (elem_simples(b)) {
            r = fmt("(%s for %s in %s)", par(expr(b), PR_TERN), alvo, it);
        } else {
            corpo = iteravel_elem(b);
            r = fmt("(_v for %s in %s for _v in %s)", alvo, it, corpo);
        }
        fecha_escopo();
        return r;
    }
    default:
        return fmt("(%s,)", par(expr(e), PR_TERN));
    }
}

/* elementos de um Map: entradas k: v, ou **dict para spread / if / for */
static char *entradas_mapa(Node *e);

static char *dict_elem(Node *e) {
    switch (e->k) {
    case N_PAIR: return fmt("{%s: %s}", par(expr(e->c[0]), PR_TERN), par(expr(e->c[1]), PR_TERN));
    case N_SPREAD: return e->flag ? fmt("(%s or {})", e_s(e->c[0])) : e_s(e->c[0]);
    case N_CIF:
        return fmt("(%s if %s else %s)", dict_elem(e->c[1]), par(expr(e->c[0]), PR_OR),
                   e->c[2] ? dict_elem(e->c[2]) : "{}");
    case N_CFOR: {
        if (e->flag) {
            /* for clássico dentro de coleção: só a forma que vira range() */
            Node *ini = e->c[0], *cond = e->c[1], *upd = e->c[3], *b = e->c[2];
            if (!ini || ini->k != N_DECLS || ini->n != 1 || !cond || cond->k != N_BINOP ||
                !upd || upd->n != 1 || cond->c[0]->k != N_ID || !igual(cond->c[0]->s, ini->c[0]->s))
                erro(e, "for clássico dentro de coleção só é suportado na forma for (var i = a; i < b; i++)");
            Node *u = upd->c[0]->c[0];
            int passo = (u->k == N_POSTINC || u->k == N_PREINC) && igual(u->s, "++") ? 1 :
                        (u->k == N_POSTINC || u->k == N_PREINC) ? -1 : 0;
            if (!passo) erro(e, "for clássico dentro de coleção só é suportado com i++ ou i--");
            const char *op = cond->s;
            abre_escopo();
            char *a = e_s(ini->c[0]->c[1]);
            char *lim = par(expr(cond->c[1]), PR_SOMA + 1);
            char *fim = igual(op, "<=") ? fmt("%s + 1", lim) : igual(op, ">=") ? fmt("%s - 1", lim) : lim;
            Var *v = declarar(ini->c[0]->s, ini->c[0]->c[0], V_LOCAL, 1);
            char *rng = passo == 1 ? fmt("range(%s, %s)", a, fim) : fmt("range(%s, %s, -1)", a, fim);
            char *r = elem_simples(b) ? fmt("(%s for %s in %s)", par(expr(b), PR_TERN), v->py, rng)
                                      : fmt("(_v for %s in %s for _v in %s)", v->py, rng, iteravel_elem(b));
            fecha_escopo();
            return r;
        }
        Node *var = e->c[0];
        abre_escopo();
        char *it = e_s(e->c[1]);
        char *alvo = var->k == N_FORVAR ? declarar(var->s, var->c[0], V_LOCAL, 0)->py : temp("e");
        char *r;
        if (e->c[2]->k == N_PAIR)
            r = fmt("{%s: %s for %s in %s}", e_s(e->c[2]->c[0]), e_s(e->c[2]->c[1]), alvo, it);
        else
            r = fmt("{_k: _v for %s in %s for _k, _v in %s.items()}", alvo, it, dict_elem(e->c[2]));
        fecha_escopo();
        return r;
    }
    default: erro(e, "elemento inválido em literal de Map");
    }
    return NULL;
}

static char *entradas_mapa(Node *n) {
    SB sb = {0};
    sb_add(&sb, "{");
    for (int i = 0; i < n->n; i++) {
        Node *e = n->c[i];
        if (i) sb_add(&sb, ", ");
        if (e->k == N_PAIR) {
            sb_add(&sb, par(expr(e->c[0]), PR_TERN)); sb_add(&sb, ": "); sb_add(&sb, par(expr(e->c[1]), PR_TERN));
        } else { sb_add(&sb, "**"); sb_add(&sb, par(ex(dict_elem(e), PR_POS), PR_POS)); }
    }
    sb_add(&sb, "}");
    return sb.b;
}

static char *itens_lista(Node *n) {
    SB sb = {0};
    sb_add(&sb, "");
    for (int i = 0; i < n->n; i++) {
        Node *e = n->c[i];
        if (i) sb_add(&sb, ", ");
        if (elem_simples(e)) sb_add(&sb, par(expr(e), PR_TERN));
        else { sb_add(&sb, "*"); sb_add(&sb, iteravel_elem(e)); }
    }
    return sb.b;
}

static int eh_mapa(Node *n) {
    if (n->n == 0) return n->flag2 != 1;     /* {} é Map; <int>{} é Set */
    Node *e = n->c[0];
    while (e->k == N_CIF || e->k == N_CFOR) e = e->k == N_CIF ? e->c[1] : e->c[2];
    if (e->k == N_SPREAD) return n->flag2 == 2 || n->flag2 == 0;
    return e->k == N_PAIR;
}

/* ---------- lambdas ---------- */

static int contem_atribuicao(Node *n) {
    if (!n) return 0;
    if (n->k == N_ASSIGN || n->k == N_PREINC || n->k == N_POSTINC) return 1;
    if (n->k == N_LAMBDA) return 0;
    for (int i = 0; i < n->n; i++) if (contem_atribuicao(n->c[i])) return 1;
    return 0;
}

static void usa_nomes(Node *n, Nomes *ns) {
    if (!n) return;
    if (n->k == N_ID) poe(ns, n->s);
    for (int i = 0; i < n->n; i++) usa_nomes(n->c[i], ns);
}

/* Variáveis de laço usadas pela closure: em Dart cada volta do for cria uma
   variável nova; em Python capturamos o valor atual com um parâmetro padrão. */
static char *capturas_laco(Node *corpo, Node *params) {
    Nomes usados = {0};
    usa_nomes(corpo, &usados);
    SB sb = {0};
    sb_add(&sb, "");
    for (int i = 0; i < fn->n_lacos; i++) {
        Laco *l = &fn->lacos[i];
        for (int j = 0; j < l->vars_laco.n; j++) {
            const char *d = l->vars_laco.v[j];
            if (!tem(&usados, d)) continue;
            int eh_param = 0;
            for (int k = 0; params && k < params->n; k++) if (igual(params->c[k]->s, d)) eh_param = 1;
            if (eh_param) continue;
            Var *v = achar_var(d);
            if (!v) continue;
            char *t = fmt("%s=%s", v->py, v->py);
            if (strstr(sb.b, t)) continue;
            if (sb.n) sb_add(&sb, ", ");
            sb_add(&sb, t);
        }
    }
    return sb.b;
}

static char *params_py(Node *ps, int com_tipos, int metodo, Node **doubles_out);

static Ex lambda_py(Node *n) {
    Node *ps = n->c[0], *body = n->c[1];
    int arrow = n->flag & F_ARROW;
    int simples = !(n->flag & (F_ASYNC | F_ASYNC_STAR | F_SYNC_STAR));
    Node *ret_expr = NULL;
    if (arrow) ret_expr = body;
    else if (body->k == N_BLOCK && body->n == 1 && body->c[0]->k == N_RETURN && body->c[0]->n)
        ret_expr = body->c[0]->c[0];
    if (simples && ret_expr && !contem_atribuicao(ret_expr)) {
        /* tenta gerar como lambda; se a expressão precisar içar defs, vira def */
        size_t antes = cur->n;
        abre_escopo();
        for (int i = 0; i < ps->n; i++) declarar(ps->c[i]->s, ps->c[i]->c[0], V_LOCAL, 0);
        char *p = params_py(ps, 0, 0, NULL);
        char *cap = capturas_laco(ret_expr, ps);
        char *corpo = par(expr(ret_expr), PR_TERN);
        fecha_escopo();
        if (cur->n == antes) {
            char *todos = *p && *cap ? fmt("%s, %s", p, cap) : *p ? p : cap;
            return ex(fmt("lambda%s%s: %s", *todos ? " " : "", todos, corpo), PR_LAMBDA);
        }
        cur->n = antes; cur->b[antes] = 0;     /* descarta e gera como def */
    }
    return ex(lambda_def(n), PR_ATOMO);
}

/* Gera a função anônima como um def auxiliar antes do comando atual */
static char *lambda_def(Node *n) {
    char *nome = temp("f");
    Node *f = mk(N_FUNC, NULL);
    add(f, NULL); add(f, NULL); add(f, n->c[0]); add(f, n->c[1]);
    f->flag = n->flag;
    f->line = n->line;
    gerar_funcao(f, ind_stmt, NULL, nome);
    return nome;
}

/* ---------- cascata ---------- */

static Ex cascata_py(Node *n) {
    char *salvo = cascata_alvo;
    char *t = temp("c");
    SB sb = {0};
    sb_add(&sb, "(");
    sb_add(&sb, fmt("%s := %s", t, par(expr(n->c[0]), PR_TERN)));
    cascata_alvo = t;
    for (int i = 1; i < n->n; i++) { sb_add(&sb, ", "); sb_add(&sb, par(expr(n->c[i]), PR_TERN)); }
    cascata_alvo = salvo;
    sb_add(&sb, fmt(", %s)[-1]", t));
    return ex(sb.b, PR_POS);
}

/* ---------- atribuição como expressão ---------- */

static Ex atribuicao_expr(Node *n) {
    Node *alvo = n->c[0];
    const char *op = n->s;
    char *val = par(expr(n->c[1]), PR_TERN);
    char opb[8] = {0};
    if (!igual(op, "=")) { strncpy(opb, op, strlen(op) - 1); }
    const char *opp = igual(opb, "~/") ? NULL : opb;

    if (alvo->k == N_ID) {
        char *a = id_py(alvo->s).s;
        if (strchr(a, '.')) goto atributo;
        if (igual(op, "=")) return ex(fmt("(%s := %s)", a, val), PR_ATOMO);
        if (igual(op, "?\?=")) return ex(fmt("(%s if %s is not None else (%s := %s))", a, a, a, val), PR_ATOMO);
        if (!opp) return ex(fmt("(%s := idiv(%s, %s))", a, a, val), PR_ATOMO);
        return ex(fmt("(%s := %s %s %s)", a, a, opp, val), PR_ATOMO);
    }
atributo:
    if (alvo->k == N_MEMBER || (alvo->k == N_ID)) {
        char *obj, *campo;
        if (alvo->k == N_ID) {
            char *a = id_py(alvo->s).s;
            char *pt = strrchr(a, '.');
            obj = strndup(a, pt - a); campo = strdup(pt + 1);
        } else {
            Node *o = alvo->c[0];
            obj = o->k == N_THIS ? strdup("self") : o->k == N_CSELF ? dup(cascata_alvo) : par(expr(o), PR_POS);
            campo = nome_py(alvo->s);
        }
        if (igual(op, "=")) return ex(fmt("set_attr(%s, '%s', %s)", obj, campo, val), PR_POS);
        if (igual(op, "?\?=")) return ex(fmt("(%s.%s if %s.%s is not None else set_attr(%s, '%s', %s))",
                                            obj, campo, obj, campo, obj, campo, val), PR_ATOMO);
        if (!opp) return ex(fmt("set_attr(%s, '%s', idiv(%s.%s, %s))", obj, campo, obj, campo, val), PR_POS);
        return ex(fmt("set_attr(%s, '%s', %s.%s %s %s)", obj, campo, obj, campo, opp, val), PR_POS);
    }
    if (alvo->k == N_INDEX) {
        Node *o = alvo->c[0];
        char *obj = o->k == N_CSELF ? dup(cascata_alvo) : par(expr(o), PR_POS);
        char *k = e_s(alvo->c[1]);
        if (igual(op, "=")) return ex(fmt("set_item(%s, %s, %s)", obj, k, val), PR_POS);
        if (igual(op, "?\?=")) return ex(fmt("(at(%s, %s) if at(%s, %s) is not None else set_item(%s, %s, %s))",
                                            obj, k, obj, k, obj, k, val), PR_ATOMO);
        return ex(fmt("set_item(%s, %s, at(%s, %s) %s %s)", obj, k, obj, k, opp ? opp : "//", val), PR_POS);
    }
    if (alvo->k == N_RECORD) erro(n, "atribuição a record só é suportada como comando");
    erro(n, "alvo de atribuição não suportado");
    return ex(NULL, 0);
}

static Ex incremento_expr(Node *n, int pos) {
    Node *alvo = n->c[0];
    const char *op = igual(n->s, "++") ? "+" : "-";
    int d = igual(n->s, "++") ? 1 : -1;
    if (alvo->k == N_ID) {
        char *a = id_py(alvo->s).s;
        if (!strchr(a, '.')) {
            if (pos) return ex(fmt("(%s := %s %s 1) %s 1", a, a, op, d > 0 ? "-" : "+"), PR_SOMA);
            return ex(fmt("(%s := %s %s 1)", a, a, op), PR_ATOMO);
        }
        char *pt = strrchr(a, '.');
        return ex(fmt("inc_attr(%s, '%s', %d%s)", strndup(a, pt - a), pt + 1, d, pos ? ", True" : ""), PR_POS);
    }
    if (alvo->k == N_MEMBER) {
        Node *o = alvo->c[0];
        char *obj = o->k == N_THIS ? strdup("self") : o->k == N_CSELF ? dup(cascata_alvo) : par(expr(o), PR_POS);
        return ex(fmt("inc_attr(%s, '%s', %d%s)", obj, nome_py(alvo->s), d, pos ? ", True" : ""), PR_POS);
    }
    if (alvo->k == N_INDEX)
        return ex(fmt("inc_item(%s, %s, %d%s)", par(expr(alvo->c[0]), PR_POS), e_s(alvo->c[1]), d, pos ? ", True" : ""), PR_POS);
    erro(n, "incremento de alvo não suportado");
    return ex(NULL, 0);
}

/* ---------- switch como expressão ---------- */

static Ex switch_expr_py(Node *n) {
    char *s = temp("s");
    SB sb = {0};
    sb_add(&sb, "");
    int primeiro = 1, fechou = 0;
    abre_escopo();
    for (int i = 1; i < n->n; i++) {
        Node *arm = n->c[i];
        char *cond;
        if (primeiro) {
            char *sub = fmt("(%s := %s)", s, par(expr(n->c[0]), PR_TERN));
            char *c = padrao_cond(arm->c[0], s, 0);
            cond = c ? fmt("(%s or True) and %s", sub, par(ex(c, PR_AND), PR_AND)) : fmt("(%s or True)", sub);
        } else cond = padrao_cond(arm->c[0], s, 0);
        if (arm->c[1]) {
            char *g = par(expr(arm->c[1]), PR_AND);
            cond = cond ? fmt("%s and %s", par(ex(cond, PR_AND), PR_AND), g) : g;
        }
        char *v = par(expr(arm->c[2]), PR_OR);
        if (!cond) {       /* curinga: último braço */
            sb_add(&sb, v);
            fechou = 1;
            break;
        }
        sb_add(&sb, fmt("%s if %s else ", v, par(ex(cond, PR_OR), PR_OR)));
        primeiro = 0;
    }
    if (!fechou) sb_add(&sb, fmt("no_match(%s)", s));
    fecha_escopo();
    return ex(fmt("(%s)", sb.b), PR_ATOMO);
}

/* ---------- expressão ---------- */

static int prec_bin(const char *op) {
    if (igual(op, "||")) return PR_OR;
    if (igual(op, "&&")) return PR_AND;
    if (igual(op, "==") || igual(op, "!=") || igual(op, "<") || igual(op, ">") || igual(op, "<=") || igual(op, ">="))
        return PR_COMP;
    if (igual(op, "|")) return PR_BOR;
    if (igual(op, "^")) return PR_BXOR;
    if (igual(op, "&")) return PR_BAND;
    if (igual(op, "<<") || igual(op, ">>") || igual(op, ">>>")) return PR_SHIFT;
    if (igual(op, "+") || igual(op, "-")) return PR_SOMA;
    return PR_MULT;
}

static int pode_comparar_direto(Node *a, Node *b) {
    return eh_literal_simples(a) || eh_literal_simples(b);
}

static Ex expr(Node *n) {
    if (!n) return ex(strdup("None"), PR_ATOMO);
    switch (n->k) {
    case N_INT: return ex(dup(n->s), PR_ATOMO);
    case N_DOUBLE: {
        char *s = n->s[0] == '.' ? fmt("0%s", n->s) : dup(n->s);
        return ex(s, PR_ATOMO);
    }
    case N_BOOL: return ex(dup(n->s), PR_ATOMO);
    case N_NULL: return ex(strdup("None"), PR_ATOMO);
    case N_STRING: return string_py(n);
    case N_STRCAT: {
        SB sb = {0};
        sb_add(&sb, "(");
        for (int i = 0; i < n->n; i++) { if (i) sb_add(&sb, " "); sb_add(&sb, string_py(n->c[i]).s); }
        sb_add(&sb, ")");
        return ex(sb.b, PR_ATOMO);
    }
    case N_ID: return id_py(n->s);
    case N_THIS: return ex(strdup("self"), PR_ATOMO);
    case N_SUPER: return ex(strdup("super()"), PR_POS);
    case N_CSELF: return ex(dup(cascata_alvo), PR_ATOMO);
    case N_CONST: {
        int salvo = em_const; em_const = 1;
        Ex e = expr(n->c[0]);
        em_const = salvo;
        return e;
    }
    case N_TYPEINST: return expr(n->c[0]);

    case N_LIST: {
        char *itens = itens_lista(n);
        if (em_const) return ex(fmt("const_list([%s])", itens), PR_POS);
        return ex(fmt("[%s]", itens), PR_ATOMO);
    }
    case N_BRACE: {
        if (eh_mapa(n)) {
            char *d = entradas_mapa(n);
            if (em_const) return ex(fmt("const_map(%s)", d), PR_POS);
            return ex(d, PR_ATOMO);
        }
        char *itens = itens_lista(n);
        return ex(fmt("%s([%s])", em_const ? "const_set" : "DartSet", itens), PR_POS);
    }
    case N_RECORD: return ex(fmt("Record(%s)", args_py(n)), PR_POS);
    case N_LAMBDA: return lambda_py(n);

    case N_BINOP: {
        const char *op = n->s;
        Node *a = n->c[0], *b = n->c[1];
        if (igual(op, "??")) {
            Ex ea = expr(a);
            char *bb = par(expr(b), PR_TERN);
            if (a->k == N_ID && ea.p == PR_ATOMO)
                return ex(fmt("%s if %s is not None else %s", ea.s, ea.s, bb), PR_TERN);
            char *t = temp("t");
            return ex(fmt("%s if (%s := %s) is not None else %s", t, t, ea.s, bb), PR_TERN);
        }
        if (igual(op, "==") || igual(op, "!=")) {
            int neg = igual(op, "!=");
            if (b->k == N_NULL || a->k == N_NULL) {
                Node *o = b->k == N_NULL ? a : b;
                return ex(fmt("%s is %sNone", par(expr(o), PR_COMP + 1), neg ? "not " : ""), PR_COMP);
            }
            if (pode_comparar_direto(a, b))
                return ex(fmt("%s %s %s", par(expr(a), PR_COMP + 1), op, par(expr(b), PR_COMP + 1)), PR_COMP);
            char *r = fmt("eq(%s, %s)", par(expr(a), PR_TERN), par(expr(b), PR_TERN));
            return neg ? ex(fmt("not %s", r), PR_NOT) : ex(r, PR_POS);
        }
        if (igual(op, "~/")) return ex(fmt("idiv(%s, %s)", par(expr(a), PR_TERN), par(expr(b), PR_TERN)), PR_POS);
        if (igual(op, "/") && eh_zero(b)) return ex(fmt("div(%s, %s)", par(expr(a), PR_TERN), par(expr(b), PR_TERN)), PR_POS);
        if (igual(op, "%") && !(b->k == N_INT || b->k == N_DOUBLE))
            return ex(fmt("mod(%s, %s)", par(expr(a), PR_TERN), par(expr(b), PR_TERN)), PR_POS);
        if (igual(op, "%") && a->k == N_UNOP)
            return ex(fmt("mod(%s, %s)", par(expr(a), PR_TERN), par(expr(b), PR_TERN)), PR_POS);
        if (igual(op, ">>>")) return ex(fmt("(%s %% (1 << 64)) >> %s", par(expr(a), PR_MULT), par(expr(b), PR_SHIFT + 1)), PR_SHIFT);
        int p = prec_bin(op);
        const char *opp = igual(op, "&&") ? "and" : igual(op, "||") ? "or" : op;
        int min_esq = p == PR_COMP ? p + 1 : p;
        return ex(fmt("%s %s %s", par(expr(a), min_esq), opp, par(expr(b), p + 1)), p);
    }
    case N_UNOP: {
        if (igual(n->s, "!")) return ex(fmt("not %s", par(expr(n->c[0]), PR_COMP + 1)), PR_NOT);
        if (igual(n->s, "await")) {
            Node *a = n->c[0];
            Node *f = a->k == N_CALL ? a->c[0] : NULL;
            int direto = f && ((f->k == N_ID && tem(&funcoes_async, f->s)) ||
                               (f->k == N_MEMBER && (tem(&funcoes_async, f->s) ||
                                (f->c[0]->k == N_ID && (igual(f->c[0]->s, "Future") || igual(f->c[0]->s, "Isolate"))))));
            if (a->k == N_CALL && a->c[0]->k == N_ID && igual(a->c[0]->s, "Future")) direto = 1;
            if (direto) return ex(fmt("await %s", par(expr(a), PR_POS)), PR_AWAIT);
            return ex(fmt("await aw(%s)", par(expr(a), PR_TERN)), PR_AWAIT);
        }
        if (igual(n->s, "-") && n->c[0]->k == N_INT) return ex(fmt("-%s", n->c[0]->s), PR_UNARIO);
        return ex(fmt("%s%s", n->s, par(expr(n->c[0]), PR_UNARIO)), PR_UNARIO);
    }
    case N_PREINC: return incremento_expr(n, 0);
    case N_POSTINC: return incremento_expr(n, 1);
    case N_ASSIGN: return atribuicao_expr(n);
    case N_TERNARY:
        return ex(fmt("%s if %s else %s", par(expr(n->c[1]), PR_OR), par(expr(n->c[0]), PR_OR),
                      par(expr(n->c[2]), PR_TERN)), PR_TERN);
    case N_IS: {
        Node *t = n->c[1];
        char *r = fmt("is_(%s, %s%s)", par(expr(n->c[0]), PR_TERN), tipo_para_is(t), t && t->flag ? ", True" : "");
        return n->flag ? ex(fmt("not %s", r), PR_NOT) : ex(r, PR_POS);
    }
    case N_AS: return expr(n->c[0]);
    case N_CALL: return chamada_py(n);
    case N_MEMBER: return membro_py(n->c[0], n->s, n->flag);
    case N_INDEX: {
        if (n->flag) {
            char *t = temp("t");
            return ex(fmt("None if (%s := %s) is None else at(%s, %s)", t, e_s(n->c[0]), t, e_s(n->c[1])), PR_TERN);
        }
        return ex(fmt("at(%s, %s)", par(expr(n->c[0]), PR_TERN), par(expr(n->c[1]), PR_TERN)), PR_POS);
    }
    case N_NOTNULL: return ex(fmt("nn(%s)", par(expr(n->c[0]), PR_TERN)), PR_POS);
    case N_CASCADE: return cascata_py(n);
    case N_THROW: return ex(fmt("raise_(%s)", par(expr(n->c[0]), PR_TERN)), PR_POS);
    case N_SWITCHE: return switch_expr_py(n);
    default:
        erro(n, fmt("expressão não suportada (%s)", nome_kind(n->k)));
    }
    return ex(NULL, 0);
}

/* ============================================================
 * 4. Padrões (Dart 3)
 *
 * padrao_cond devolve uma condição Python que testa o padrão sobre "subj"
 * e liga as variáveis com := (NULL quando o padrão sempre casa).
 * padrao_atribuir gera atribuições para padrões irrefutáveis (declarações).
 * ============================================================ */

static char *e_and(char *a, char *b) {
    if (!a) return b;
    if (!b) return a;
    return fmt("%s and %s", a, b);
}

static char *liga(const char *nome, Node *tipo, const char *subj) {
    Var *v = declarar(nome, tipo, V_LOCAL, 1);
    return fmt("((%s := %s) is %s or True)", v->py, subj, v->py);
}

static char *campo_nome(Node *f) {
    /* nome do campo de um P_FIELD: explícito (nome: p) ou implícito (:p) */
    if (f->s && *f->s) return f->s;
    Node *p = f->c[0];
    while (p && (p->k == P_NULLCHECK || p->k == P_NULLASSERT || p->k == P_CAST)) p = p->c[0];
    if (p && (p->k == P_VAR || p->k == P_IDENT)) return p->s;
    return NULL;
}

static char *padrao_cond(Node *p, const char *subj, int decl) {
    switch (p->k) {
    case P_WILD: return NULL;
    case P_IDENT:
        if (igual(p->s, "_")) return NULL;
        if (decl) return liga(p->s, NULL, subj);
        return fmt("eq(%s, %s)", subj, id_py(p->s).s);
    case P_VAR: {
        char *t = p->c[0] ? fmt("is_(%s, %s)", subj, tipo_para_is(p->c[0])) : NULL;
        if (igual(p->s, "_")) return t;
        return e_and(t, liga(p->s, p->c[0], subj));
    }
    case P_CONST: {
        Node *c = p->c[0];
        if (c->k == N_NULL) return fmt("%s is None", subj);
        if (eh_literal_simples(c)) {
            if (c->k == N_BOOL) return fmt("%s is %s", subj, c->s);
            return fmt("%s == %s", subj, par(expr(c), PR_COMP + 1));
        }
        return fmt("eq(%s, %s)", subj, e_s(c));
    }
    case P_REL: {
        const char *op = p->s;
        return fmt("%s %s %s", subj, op, par(expr(p->c[0]), PR_COMP + 1));
    }
    case P_OR: {
        char *a = padrao_cond(p->c[0], subj, decl), *b = padrao_cond(p->c[1], subj, decl);
        if (!a || !b) return NULL;
        return fmt("(%s or %s)", a, b);
    }
    case P_AND:
        return e_and(padrao_cond(p->c[0], subj, decl), padrao_cond(p->c[1], subj, decl));
    case P_CAST:
    case P_NULLASSERT:
        return padrao_cond(p->c[0], subj, decl);
    case P_NULLCHECK:
        return e_and(fmt("%s is not None", subj), padrao_cond(p->c[0], subj, decl));
    case P_RECORD: {
        int npos = 0;
        SB nomes = {0};
        sb_add(&nomes, "");
        for (int i = 0; i < p->n; i++) {
            char *cn = p->c[i]->s ? campo_nome(p->c[i]) : NULL;
            if (!p->c[i]->s) npos++;
            else { if (nomes.n) sb_add(&nomes, ", "); sb_add(&nomes, fmt("'%s'", cn)); }
        }
        char *c = fmt("rec_shape(%s, %d%s%s%s)", subj, npos, nomes.n ? ", (" : "", nomes.b,
                      nomes.n ? (strchr(nomes.b, ',') ? ")" : ",)") : "");
        int ip = 0;
        for (int i = 0; i < p->n; i++) {
            Node *f = p->c[i];
            char *sub = f->s ? fmt("%s.%s", subj, nome_py(campo_nome(f))) : fmt("%s[%d]", subj, ip++);
            c = e_and(c, padrao_cond(f->c[0], sub, decl));
        }
        return c;
    }
    case P_OBJECT: {
        Classe *cl = achar_classe(p->s);
        char *tipo = cl ? strdup(cl->nome) : tipo_para_is(mk(N_TYPE, p->s));
        if (igual(p->s, "MapEntry")) tipo = strdup("MapEntry");
        char *c = fmt("is_(%s, %s)", subj, tipo);
        for (int i = 0; i < p->n; i++) {
            Node *f = p->c[i];
            char *cn = campo_nome(f);
            char *sub = na_lista(core_getters, cn) ? fmt("dc.%s(%s)", cn, subj) : fmt("%s.%s", subj, nome_py(cn));
            c = e_and(c, padrao_cond(f->c[0], sub, decl));
        }
        return c;
    }
    case P_LIST: {
        int n = p->n, rest = -1;
        for (int i = 0; i < n; i++) if (p->c[i]->k == P_REST) rest = i;
        char *c = rest < 0 ? fmt("is_(%s, 'List') and len(%s) == %d", subj, subj, n)
                           : fmt("is_(%s, 'List') and len(%s) >= %d", subj, subj, n - 1);
        for (int i = 0; i < n; i++) {
            Node *e = p->c[i];
            if (e->k == P_REST) {
                if (e->n) c = e_and(c, padrao_cond(e->c[0], fmt("%s[%d:len(%s) - %d]", subj, i, subj, n - 1 - i), decl));
                continue;
            }
            char *sub = (rest >= 0 && i > rest) ? fmt("%s[%d]", subj, i - n) : fmt("%s[%d]", subj, i);
            c = e_and(c, padrao_cond(e, sub, decl));
        }
        return c;
    }
    case P_MAP: {
        char *c = fmt("is_(%s, 'Map')", subj);
        for (int i = 0; i < p->n; i++) {
            Node *e = p->c[i];
            char *k = e_s(e->c[0]);
            c = e_and(c, fmt("%s in %s", k, subj));
            c = e_and(c, padrao_cond(e->c[1], fmt("%s[%s]", subj, k), decl));
        }
        return c;
    }
    default:
        erro(p, fmt("padrão não suportado (%s)", nome_kind(p->k)));
    }
    return NULL;
}

static void padrao_atribuir(Node *p, const char *subj, int ind) {
    switch (p->k) {
    case P_WILD: return;
    case P_IDENT: case P_VAR:
        if (igual(p->s, "_")) return;
        linha(ind, "%s = %s", declarar(p->s, p->k == P_VAR ? p->c[0] : NULL, V_LOCAL, 1)->py, subj);
        return;
    case P_CAST: case P_NULLASSERT: case P_NULLCHECK:
        padrao_atribuir(p->c[0], subj, ind);
        return;
    case P_RECORD: {
        int ip = 0;
        /* (a, b) = expr com só variáveis simples: desempacota direto */
        int simples = 1;
        for (int i = 0; i < p->n; i++)
            if (p->c[i]->s || !(p->c[i]->c[0]->k == P_VAR || p->c[i]->c[0]->k == P_IDENT)) simples = 0;
        if (simples && p->n > 1) {
            SB sb = {0};
            sb_add(&sb, "");
            for (int i = 0; i < p->n; i++) {
                Node *v = p->c[i]->c[0];
                if (i) sb_add(&sb, ", ");
                sb_add(&sb, igual(v->s, "_") ? "_" : declarar(v->s, v->k == P_VAR ? v->c[0] : NULL, V_LOCAL, 1)->py);
            }
            linha(ind, "%s = %s", sb.b, subj);
            return;
        }
        for (int i = 0; i < p->n; i++) {
            Node *f = p->c[i];
            char *sub = f->s ? fmt("%s.%s", subj, nome_py(campo_nome(f))) : fmt("%s[%d]", subj, ip++);
            padrao_atribuir(f->c[0], sub, ind);
        }
        return;
    }
    case P_OBJECT:
        for (int i = 0; i < p->n; i++) {
            Node *f = p->c[i];
            char *cn = campo_nome(f);
            char *sub = na_lista(core_getters, cn) ? fmt("dc.%s(%s)", cn, subj) : fmt("%s.%s", subj, nome_py(cn));
            padrao_atribuir(f->c[0], sub, ind);
        }
        return;
    case P_LIST:
        for (int i = 0; i < p->n; i++) padrao_atribuir(p->c[i], fmt("%s[%d]", subj, i), ind);
        return;
    case P_MAP:
        for (int i = 0; i < p->n; i++)
            padrao_atribuir(p->c[i]->c[1], fmt("%s[%s]", subj, e_s(p->c[i]->c[0])), ind);
        return;
    default:
        erro(p, "padrão não suportado em declaração");
    }
}

/* ============================================================
 * 5. Comandos
 * ============================================================ */

static void corpo_bloco(Node *n, int ind) {
    size_t antes = cur->n;
    abre_escopo();
    if (n && n->k == N_BLOCK) for (int i = 0; i < n->n; i++) comando(n->c[i], ind);
    else if (n) comando(n, ind);
    fecha_escopo();
    if (cur->n == antes) linha(ind, "pass");
}

/* valor a atribuir a uma variável double: 0 vira 0.0 */
static char *valor_para(Node *tipo, Node *e) {
    if (tipo_eh(tipo, "double") && e && e->k == N_INT) return fmt("%s.0", e->s);
    if (tipo_eh(tipo, "double") && e && e->k == N_UNOP && e->c[0]->k == N_INT) return fmt("-%s.0", e->c[0]->s);
    return par(expr(e), PR_TERN);
}

static void declaracao(Node *d, int ind, int modulo) {
    Node *tipo = d->c[0], *init = d->c[1];
    int salvo = em_const;
    if (d->flag & D_CONST) em_const = 1;
    char *val = init ? valor_para(tipo, init) : strdup("None");
    if (init && tipo && tipo->k == N_TYPE && tipo->n && init->k == N_CALL && init->c[0]->k == N_ID) {
        Classe *c = classe_de(init->c[0]);
        if (c && c->tparams && igual(c->nome, tipo->s) && !em_const)
            val = fmt("com_targs(%s, %s)", val, nomes_tipos(tipo));
    }
    em_const = salvo;
    Var *v = declarar(d->s, tipo, V_LOCAL, !modulo);
    if (modulo) poe(&modulo_fn.nomes_py, v->py);
    linha(ind, "%s = %s", v->py, val);
}

static Var *var_do_alvo(Node *alvo) { return alvo->k == N_ID ? achar_var(alvo->s) : NULL; }

static void marca_nonlocal(const char *dart) {
    Var *v = achar_var(dart);
    if (!v || v->k != V_LOCAL || v->dono == fn) return;
    /* atribuição dentro de um método a um membro implícito não é variável */
    if (v->dono == &modulo_fn) poe(&fn->globais, v->py);
    else poe(&fn->nonlocais, v->py);
}

static void marca_atribuicoes(Node *n) {
    /* registra nonlocal/global para toda atribuição a variável externa no comando */
    if (!n || n->k == N_LAMBDA || n->k == N_FUNC) return;
    if ((n->k == N_ASSIGN || n->k == N_PREINC || n->k == N_POSTINC) && n->c[0]->k == N_ID) {
        Var *v = achar_var(n->c[0]->s);
        if (v) {
            Func *f = fn;
            while (f && !f->classe && f->pai) f = f->pai;
            int membro = f && f->classe && membro_de(f->classe, n->c[0]->s) && v->dono == &modulo_fn;
            if (!membro) marca_nonlocal(n->c[0]->s);
        }
    }
    if (n->k == N_ASSIGN && n->c[0]->k == N_RECORD)
        for (int i = 0; i < n->c[0]->n; i++) if (n->c[0]->c[i]->k == N_ID) marca_nonlocal(n->c[0]->c[i]->s);
    for (int i = 0; i < n->n; i++) marca_atribuicoes(n->c[i]);
}

static void atribuicao_cmd(Node *n, int ind) {
    Node *alvo = n->c[0];
    const char *op = n->s;
    /* (a, b) = (b, a + b) */
    if (alvo->k == N_RECORD) {
        SB sb = {0};
        sb_add(&sb, "");
        for (int i = 0; i < alvo->n; i++) { if (i) sb_add(&sb, ", "); sb_add(&sb, e_s(alvo->c[i])); }
        Node *v = n->c[1];
        if (v->k == N_RECORD) {
            SB vs = {0};
            sb_add(&vs, "");
            for (int i = 0; i < v->n; i++) { if (i) sb_add(&vs, ", "); sb_add(&vs, par(expr(v->c[i]), PR_TERN)); }
            linha(ind, "%s = %s", sb.b, vs.b);
        } else linha(ind, "%s = %s", sb.b, e_s(v));
        return;
    }
    /* a = b = 0 encadeado */
    if (igual(op, "=") && n->c[1]->k == N_ASSIGN && igual(n->c[1]->s, "=")) {
        SB sb = {0};
        sb_add(&sb, "");
        Node *x = n;
        Node *tipo = NULL;
        while (x->k == N_ASSIGN && igual(x->s, "=")) {
            Var *v = var_do_alvo(x->c[0]);
            if (v && v->tipo) tipo = v->tipo;
            sb_add(&sb, x->c[0]->k == N_INDEX ? fmt("%s[%s]", par(expr(x->c[0]->c[0]), PR_POS), e_s(x->c[0]->c[1]))
                                              : e_s(x->c[0]));
            sb_add(&sb, " = ");
            x = x->c[1];
        }
        linha(ind, "%s%s", sb.b, valor_para(tipo, x));
        return;
    }
    char *alvo_s;
    if (alvo->k == N_INDEX) alvo_s = fmt("%s[%s]", par(expr(alvo->c[0]), PR_POS), e_s(alvo->c[1]));
    else if (alvo->k == N_ID || alvo->k == N_MEMBER) alvo_s = e_s(alvo);
    else { erro(n, "alvo de atribuição inválido"); return; }
    if (alvo->k == N_MEMBER && strncmp(alvo_s, "dc.", 3) == 0)
        alvo_s = fmt("%s.%s", par(expr(alvo->c[0]), PR_POS), nome_py(alvo->s));
    Var *v = var_do_alvo(alvo);
    Node *tipo = v ? v->tipo : NULL;
    if (igual(op, "=")) { linha(ind, "%s = %s", alvo_s, valor_para(tipo, n->c[1])); return; }
    char *val = par(expr(n->c[1]), PR_TERN);
    if (igual(op, "?\?=")) {
        char *leitura = alvo->k == N_INDEX ? fmt("at(%s, %s)", par(expr(alvo->c[0]), PR_TERN), e_s(alvo->c[1])) : alvo_s;
        linha(ind, "if %s is None:", leitura);
        linha(ind + 1, "%s = %s", alvo_s, val);
        return;
    }
    if (igual(op, "~/=")) { linha(ind, "%s = idiv(%s, %s)", alvo_s, alvo_s, val); return; }
    linha(ind, "%s %s %s", alvo_s, op, val);
}

static void expr_cmd(Node *e, int ind) {
    switch (e->k) {
    case N_ASSIGN: atribuicao_cmd(e, ind); return;
    case N_PREINC: case N_POSTINC: {
        Node *alvo = e->c[0];
        char *a = alvo->k == N_INDEX ? fmt("%s[%s]", par(expr(alvo->c[0]), PR_POS), e_s(alvo->c[1])) : e_s(alvo);
        linha(ind, "%s %s= 1", a, igual(e->s, "++") ? "+" : "-");
        return;
    }
    case N_CASCADE: {
        char *t = temp("c");
        linha(ind, "%s = %s", t, e_s(e->c[0]));
        char *salvo = cascata_alvo;
        cascata_alvo = t;
        for (int i = 1; i < e->n; i++) expr_cmd(e->c[i], ind);
        cascata_alvo = salvo;
        return;
    }
    case N_THROW:
        linha(ind, "raise_(%s)", e_s(e->c[0]));
        return;
    default:
        linha(ind, "%s", e_s(e));
    }
}

static Laco *novo_laco(void) {
    Laco *l = &fn->lacos[fn->n_lacos++];
    memset(l, 0, sizeof(Laco));
    return l;
}

static int contem_break_rotulo(Node *n, const char *r) {
    if (!n) return 0;
    if (n->k == N_BREAK && igual(n->s, r)) return 1;
    if (n->k == N_FUNC || n->k == N_LAMBDA) return 0;
    for (int i = 0; i < n->n; i++) if (contem_break_rotulo(n->c[i], r)) return 1;
    return 0;
}

static char *rotulo_pendente = NULL;

/* depois de um laço interno: se ele saiu com "break rotulo", sai deste também */
static void checa_rotulos(Node *corpo, int ind) {
    for (int i = fn->n_lacos - 1; i >= 0; i--) {
        Laco *l = &fn->lacos[i];
        if (l->rotulo && l->flag_break && contem_break_rotulo(corpo, l->rotulo)) {
            linha(ind, "if %s:", l->flag_break);
            linha(ind + 1, "break");
            return;
        }
    }
}

static void laco_corpo(Node *corpo, int ind, Laco *l) {
    (void)l;
    corpo_bloco(corpo, ind);
}

/* for (var i = A; i < B; i++) -> for i in range(A, B) */
static int for_range(Node *n, int ind, Laco **lout) {
    Node *ini = n->c[0], *cond = n->c[1], *upd = n->c[2], *body = n->c[3];
    if (!ini || !cond || !upd || ini->k != N_DECLS || ini->n != 1 || upd->n != 1) return 0;
    Node *d = ini->c[0];
    if (!d->c[1]) return 0;
    const char *v = d->s;
    if (cond->k != N_BINOP || cond->c[0]->k != N_ID || !igual(cond->c[0]->s, v)) return 0;
    const char *op = cond->s;
    int cresc = igual(op, "<") || igual(op, "<="), decr = igual(op, ">") || igual(op, ">=");
    if (!cresc && !decr) return 0;
    Node *u = upd->c[0]->c[0];
    long passo;
    if ((u->k == N_POSTINC || u->k == N_PREINC) && u->c[0]->k == N_ID && igual(u->c[0]->s, v))
        passo = igual(u->s, "++") ? 1 : -1;
    else if (u->k == N_ASSIGN && u->c[0]->k == N_ID && igual(u->c[0]->s, v) && u->c[1]->k == N_INT &&
             (igual(u->s, "+=") || igual(u->s, "-="))) {
        passo = strtol(u->c[1]->s, NULL, 0);
        if (passo <= 0) return 0;
        if (igual(u->s, "-=")) passo = -passo;
    } else return 0;
    if ((cresc && passo < 0) || (decr && passo > 0)) return 0;
    /* o corpo não pode alterar a variável de controle; o limite tem de ser fixo */
    Nomes atr = {0};
    usa_nomes(cond->c[1], &atr);
    if (tem(&atr, v)) return 0;
    if (contem_atribuicao(body)) {
        /* só recusa se o corpo atribuir à própria variável */
        Node *pilha[4096]; int topo = 0; pilha[topo++] = body;
        while (topo) {
            Node *x = pilha[--topo];
            if (!x) continue;
            if ((x->k == N_ASSIGN || x->k == N_PREINC || x->k == N_POSTINC) && x->c[0]->k == N_ID && igual(x->c[0]->s, v)) return 0;
            for (int i = 0; i < x->n && topo < 4090; i++) pilha[topo++] = x->c[i];
        }
    }
    /* o limite não pode depender de algo alterado no corpo (ex.: lista.length com add) */
    if (cond->c[1]->k != N_INT && cond->c[1]->k != N_ID && cond->c[1]->k != N_MEMBER) return 0;

    char *a = par(expr(d->c[1]), PR_TERN);
    Node *lim = cond->c[1];
    int incl = igual(op, "<=") || igual(op, ">=");
    char *b;
    if (incl && lim->k == N_INT) b = fmt("%ld", strtol(lim->s, NULL, 0) + (cresc ? 1 : -1));
    else if (incl) b = fmt("%s %s 1", par(expr(lim), PR_SOMA + 1), cresc ? "+" : "-");
    else b = par(expr(lim), PR_TERN);
    abre_escopo();
    Var *var = declarar(v, d->c[0], V_LOCAL, 1);
    if (passo == 1 && igual(a, "0")) linha(ind, "for %s in range(%s):", var->py, b);
    else if (passo == 1) linha(ind, "for %s in range(%s, %s):", var->py, a, b);
    else linha(ind, "for %s in range(%s, %s, %ld):", var->py, a, b, passo);
    Laco *l = novo_laco();
    poe(&l->vars_laco, v);
    *lout = l;
    if (rotulo_pendente) { l->rotulo = rotulo_pendente; rotulo_pendente = NULL; }
    if (l->rotulo && contem_break_rotulo(body, l->rotulo)) {
        l->flag_break = temp("sair");
        /* a flag precisa existir antes do laço */
        char *ult = cur->b + cur->n - 1;
        (void)ult;
    }
    corpo_bloco(body, ind + 1);
    fn->n_lacos--;
    fecha_escopo();
    return 1;
}

static void comando_for(Node *n, int ind) {
    Laco *l = NULL;
    char *rot = rotulo_pendente;
    if (rot && contem_break_rotulo(n->c[3], rot)) {
        /* "break rotulo" vindo de um laço interno: usa uma flag */
    }
    if (for_range(n, ind, &l)) { checa_rotulos(n, ind); return; }
    rotulo_pendente = rot;
    abre_escopo();
    if (n->c[0]) {
        if (n->c[0]->k == N_DECLS) for (int i = 0; i < n->c[0]->n; i++) declaracao(n->c[0]->c[i], ind, 0);
        else for (int i = 0; i < n->c[0]->n; i++) comando(n->c[0]->c[i], ind);
    }
    linha(ind, "while %s:", n->c[1] ? e_s(n->c[1]) : "True");
    l = novo_laco();
    l->atualizacao = n->c[2];
    if (rotulo_pendente) { l->rotulo = rotulo_pendente; rotulo_pendente = NULL; }
    if (n->c[0] && n->c[0]->k == N_DECLS)
        for (int i = 0; i < n->c[0]->n; i++) poe(&l->vars_laco, n->c[0]->c[i]->s);
    corpo_bloco(n->c[3], ind + 1);
    if (n->c[2]) for (int i = 0; i < n->c[2]->n; i++) comando(n->c[2]->c[i], ind + 1);
    fn->n_lacos--;
    fecha_escopo();
}

static void comando_forin(Node *n, int ind) {
    Node *var = n->c[0];
    char *it = e_s(n->c[1]);
    int await_for = n->flag;
    abre_escopo();
    Laco *l;
    char *rot = rotulo_pendente; rotulo_pendente = NULL;
    char *flag = NULL;
    if (rot && contem_break_rotulo(n->c[2], rot)) {
        flag = temp("sair");
        linha(ind, "%s = False", flag);
    }
    if (var->k == N_FORVAR) {
        Var *v;
        if (var->flag) { v = achar_var(var->s); if (!v) v = declarar(var->s, NULL, V_LOCAL, 0); }
        else v = declarar(var->s, var->c[0], V_LOCAL, 1);
        linha(ind, "%sfor %s in %s:", await_for ? "async " : "", v->py, it);
        l = novo_laco();
        poe(&l->vars_laco, var->s);
        l->rotulo = rot; l->flag_break = flag;
        corpo_bloco(n->c[2], ind + 1);
    } else {
        char *t = temp("e");
        linha(ind, "%sfor %s in %s:", await_for ? "async " : "", t, it);
        l = novo_laco();
        l->rotulo = rot; l->flag_break = flag;
        abre_escopo();
        int antes_n = 0; (void)antes_n;
        padrao_atribuir(var, t, ind + 1);
        for (Var *v = esc->vars; v; v = v->prox) poe(&l->vars_laco, v->dart);
        corpo_bloco(n->c[2], ind + 1);
        fecha_escopo();
    }
    fn->n_lacos--;
    fecha_escopo();
    checa_rotulos(n, ind);
}

static void comando_switch(Node *n, int ind) {
    char *s = temp("s");
    linha(ind, "%s = %s", s, e_s(n->c[0]));
    SB conds = {0};
    sb_add(&conds, "");
    int primeiro = 1;
    Laco *l = novo_laco();
    l->eh_switch = 1;
    for (int i = 1; i < n->n; i++) {
        Node *cl = n->c[i];
        Node *corpo;
        abre_escopo();
        if (cl->k == N_CASE) {
            char *c = padrao_cond(cl->c[0], s, 0);
            if (cl->c[1]) c = e_and(c ? par(ex(c, PR_AND), PR_AND) : NULL, par(expr(cl->c[1]), PR_AND));
            if (!c) c = strdup("True");
            if (conds.n) sb_add(&conds, " or ");
            sb_add(&conds, par(ex(c, PR_OR), PR_OR + 1));
            corpo = cl->c[2];
            if (corpo->n == 0 && i + 1 < n->n) { fecha_escopo(); continue; }   /* case vazio: junta com o próximo */
            linha(ind, "%s %s:", primeiro ? "if" : "elif", conds.b);
        } else {
            corpo = cl->c[0];
            if (primeiro) linha(ind, "if True:");
            else linha(ind, "else:");
        }
        conds.n = 0; conds.b[0] = 0;
        primeiro = 0;
        /* o break no fim do case só encerra o switch */
        Node *b = mk(N_BLOCK, NULL);
        for (int j = 0; j < corpo->n; j++) {
            if (j == corpo->n - 1 && corpo->c[j]->k == N_BREAK && !corpo->c[j]->s) break;
            add(b, corpo->c[j]);
        }
        corpo_bloco(b, ind + 1);
        fecha_escopo();
    }
    fn->n_lacos--;
}

static void comando_try(Node *n, int ind) {
    linha(ind, "try:");
    corpo_bloco(n->c[0], ind + 1);
    Node *catches = n->c[1];
    if (catches && catches->n) {
        char *ex_ = temp("ex");
        linha(ind, "except Exception as %s:", ex_);
        char *e = temp("erro");
        linha(ind + 1, "%s = dart_exc(%s)", e, ex_);
        int tudo = 0;
        for (int i = 0; i < catches->n; i++) {
            Node *c = catches->c[i];
            int ind2 = ind + 1;
            if (c->c[0]) {
                linha(ind + 1, "%s is_(%s, %s):", i == 0 ? "if" : "elif", e, tipo_para_is(c->c[0]));
                ind2 = ind + 2;
            } else {
                if (i > 0) { linha(ind + 1, "else:"); ind2 = ind + 2; }
                tudo = 1;
            }
            abre_escopo();
            if (c->s) linha(ind2, "%s = %s", declarar(c->s, c->c[0], V_LOCAL, 1)->py, e);
            if (c->s2) linha(ind2, "%s = StackTrace(%s)", declarar(c->s2, NULL, V_LOCAL, 1)->py, ex_);
            corpo_bloco(c->c[1], ind2);
            fecha_escopo();
            if (tudo) break;
        }
        if (!tudo) { linha(ind + 1, "else:"); linha(ind + 2, "raise"); }
    }
    if (n->c[2]) {
        linha(ind, "finally:");
        corpo_bloco(n->c[2], ind + 1);
    }
}

static void comando(Node *n, int ind) {
    if (!n) return;
    int salvo_ind = ind_stmt;
    ind_stmt = ind;
    marca_atribuicoes(n->k == N_BLOCK || n->k == N_IF || n->k == N_WHILE || n->k == N_FOR ||
                      n->k == N_FORIN || n->k == N_DOWHILE || n->k == N_TRY || n->k == N_SWITCH ||
                      n->k == N_IFCASE || n->k == N_LABELED ? NULL : n);
    switch (n->k) {
    case N_EMPTY: break;
    case N_BLOCK: corpo_bloco(n, ind); break;
    case N_DECLS: for (int i = 0; i < n->n; i++) declaracao(n->c[i], ind, 0); break;
    case N_PATDECL: {
        Node *p = n->c[0], *v = n->c[1];
        if (p->k == P_RECORD && v->k == N_RECORD && v->n == p->n) {
            int ok = 1;
            for (int i = 0; i < p->n; i++) if (p->c[i]->s || v->c[i]->k == N_NAMEDARG) ok = 0;
            if (ok) {
                SB vs = {0};
                sb_add(&vs, "");
                for (int i = 0; i < v->n; i++) { if (i) sb_add(&vs, ", "); sb_add(&vs, par(expr(v->c[i]), PR_TERN)); }
                SB ns = {0};
                sb_add(&ns, "");
                for (int i = 0; i < p->n; i++) {
                    Node *pv = p->c[i]->c[0];
                    if (i) sb_add(&ns, ", ");
                    sb_add(&ns, (pv->k == P_VAR || pv->k == P_IDENT) && !igual(pv->s, "_")
                                ? declarar(pv->s, pv->k == P_VAR ? pv->c[0] : NULL, V_LOCAL, 1)->py : "_");
                }
                linha(ind, "%s = %s", ns.b, vs.b);
                break;
            }
        }
        char *val = e_s(v);
        int simples = p->k == P_RECORD;
        for (int i = 0; simples && i < p->n; i++)
            if (p->c[i]->s || !(p->c[i]->c[0]->k == P_VAR || p->c[i]->c[0]->k == P_IDENT)) simples = 0;
        if (simples && p->n > 1) { padrao_atribuir(p, val, ind); break; }
        char *t = temp("d");
        linha(ind, "%s = %s", t, val);
        padrao_atribuir(p, t, ind);
        break;
    }
    case N_EXPRSTMT: expr_cmd(n->c[0], ind); break;
    case N_FUNC: {
        Var *v = declarar(n->s, NULL, V_FUNC, 1);
        gerar_funcao(n, ind, NULL, v->py);
        break;
    }
    case N_IF: {
        linha(ind, "if %s:", e_s(n->c[0]));
        corpo_bloco(n->c[1], ind + 1);
        Node *s = n->c[2];
        while (s && s->k == N_IF) {
            size_t antes = cur->n;
            char *c = e_s(s->c[0]);
            if (cur->n != antes) {       /* a condição içou uma função: usa else + if */
                char *icado = strdup(cur->b + antes);
                cur->n = antes; cur->b[antes] = 0;
                linha(ind, "else:");
                sb_add(cur, icado);
                comando(s, ind + 1);
                s = NULL;
                goto fim_if;
            }
            linha(ind, "elif %s:", c);
            corpo_bloco(s->c[1], ind + 1);
            s = s->c[2];
        }
        if (s) { linha(ind, "else:"); corpo_bloco(s, ind + 1); }
    fim_if:
        break;
    }
    case N_IFCASE: {
        char *s = temp("s");
        abre_escopo();
        char *c = padrao_cond(n->c[1], s, 0);
        char *sub = fmt("(%s := %s)", s, par(expr(n->c[0]), PR_TERN));
        c = c ? fmt("(%s or True) and %s", sub, c) : fmt("(%s or True)", sub);
        if (n->c[2]) c = fmt("%s and %s", c, par(expr(n->c[2]), PR_AND));
        linha(ind, "if %s:", c);
        corpo_bloco(n->c[3], ind + 1);
        fecha_escopo();
        if (n->c[4]) { linha(ind, "else:"); corpo_bloco(n->c[4], ind + 1); }
        break;
    }
    case N_WHILE: {
        char *rot = rotulo_pendente; rotulo_pendente = NULL;
        char *flag = NULL;
        if (rot && contem_break_rotulo(n->c[1], rot)) { flag = temp("sair"); linha(ind, "%s = False", flag); }
        linha(ind, "while %s:", e_s(n->c[0]));
        Laco *l = novo_laco();
        l->rotulo = rot; l->flag_break = flag;
        corpo_bloco(n->c[1], ind + 1);
        fn->n_lacos--;
        checa_rotulos(n, ind);
        break;
    }
    case N_DOWHILE: {
        char *rot = rotulo_pendente; rotulo_pendente = NULL;
        linha(ind, "while True:");
        Laco *l = novo_laco();
        l->cond_do = n->c[1];
        l->rotulo = rot;
        corpo_bloco(n->c[0], ind + 1);
        linha(ind + 1, "if not %s:", par(expr(n->c[1]), PR_COMP + 1));
        linha(ind + 2, "break");
        fn->n_lacos--;
        break;
    }
    case N_FOR: comando_for(n, ind); break;
    case N_FORIN: comando_forin(n, ind); break;
    case N_SWITCH: comando_switch(n, ind); break;
    case N_LABELED:
        rotulo_pendente = n->s;
        comando(n->c[0], ind);
        rotulo_pendente = NULL;
        break;
    case N_BREAK: {
        if (n->s) {
            for (int i = fn->n_lacos - 1; i >= 0; i--) {
                Laco *l = &fn->lacos[i];
                if (igual(l->rotulo, n->s)) {
                    if (i == fn->n_lacos - 1) linha(ind, "break");
                    else { linha(ind, "%s = True", l->flag_break); linha(ind, "break"); }
                    goto fim_break;
                }
            }
            erro(n, "rótulo de break não encontrado");
        }
        /* break dentro de switch (sem ser o último do case) */
        if (fn->n_lacos && fn->lacos[fn->n_lacos - 1].eh_switch) { linha(ind, "pass  # break do switch"); break; }
        linha(ind, "break");
    fim_break:
        break;
    }
    case N_CONTINUE: {
        int i = fn->n_lacos - 1;
        while (i >= 0 && fn->lacos[i].eh_switch) i--;
        if (i >= 0) {
            Laco *l = &fn->lacos[i];
            if (l->atualizacao) for (int j = 0; j < l->atualizacao->n; j++) comando(l->atualizacao->c[j], ind);
            if (l->cond_do) { linha(ind, "if not %s:", par(expr(l->cond_do), PR_COMP + 1)); linha(ind + 1, "break"); }
        }
        linha(ind, "continue");
        break;
    }
    case N_RETURN:
        if (n->n && n->c[0]) linha(ind, "return %s", e_s(n->c[0]));
        else linha(ind, "return");
        break;
    case N_TRY: comando_try(n, ind); break;
    case N_RETHROW: linha(ind, "raise"); break;
    case N_YIELD:
        if (!n->flag) linha(ind, "yield %s", e_s(n->c[0]));
        else if (fn->eh_async_gen) {
            char *t = temp("y");
            linha(ind, "async for %s in %s:", t, e_s(n->c[0]));
            linha(ind + 1, "yield %s", t);
        } else linha(ind, "yield from %s", e_s(n->c[0]));
        break;
    case N_ASSERT: linha(ind, "assert_(%s)", args_py(n->c[0])); break;
    default:
        erro(n, fmt("comando não suportado (%s)", nome_kind(n->k)));
    }
    ind_stmt = salvo_ind;
}

/* ============================================================
 * 6. Funções, classes e enums
 * ============================================================ */

static char *tipo_hint(Node *t);

static char *tipo_hint(Node *t) {
    if (!t) return NULL;
    if (t->k == N_FTYPE) return strdup("Callable");
    if (t->k == N_RTYPE) return strdup("Record");
    const char *s = t->s;
    char *b = NULL;
    if (igual(s, "int")) b = strdup("int");
    else if (igual(s, "double")) b = strdup("float");
    else if (igual(s, "num")) b = strdup("int | float");
    else if (igual(s, "String")) b = strdup("str");
    else if (igual(s, "bool")) b = strdup("bool");
    else if (igual(s, "void")) b = strdup("None");
    else if (igual(s, "List") || igual(s, "Map")) {
        const char *py = igual(s, "List") ? "list" : "dict";
        SB sb = {0};
        sb_add(&sb, py);
        int ok = t->n > 0;
        for (int i = 0; i < t->n; i++) if (!tipo_hint(t->c[i])) ok = 0;
        if (ok) {
            sb_add(&sb, "[");
            for (int i = 0; i < t->n; i++) { if (i) sb_add(&sb, ", "); sb_add(&sb, tipo_hint(t->c[i])); }
            sb_add(&sb, "]");
        }
        b = sb.b;
    }
    else if (igual(s, "Set")) b = strdup("DartSet");
    else if (igual(s, "Future") || igual(s, "Stream") || igual(s, "Duration") || igual(s, "Iterable")) b = strdup(s);
    else if (achar_classe(s)) b = strdup(s);
    else return NULL;
    if (t->flag && !igual(b, "None")) return fmt("%s | None", b);
    return b;
}

/* lista de parâmetros Python; doubles_out recebe os parâmetros double (para converter) */
static char *params_py(Node *ps, int com_tipos, int metodo, Node **doubles_out) {
    SB sb = {0};
    sb_add(&sb, metodo ? "self" : "");
    int asterisco = 0;
    for (int i = 0; ps && i < ps->n; i++) {
        Node *p = ps->c[i];
        if (sb.n) sb_add(&sb, ", ");
        if ((p->flag == P_NOMEADO || p->flag == P_NOMEADO_REQ) && !asterisco) { sb_add(&sb, "*, "); asterisco = 1; }
        Var *v = achar_var(p->s);
        sb_add(&sb, v ? v->py : nome_py(p->s));
        char *h = com_tipos ? tipo_hint(p->c[0]) : NULL;
        if (h) { sb_add(&sb, ": "); sb_add(&sb, h); }
        if (p->c[1]) {
            int salvo = em_const; em_const = 1;
            char *d = valor_para(p->c[0], p->c[1]);
            em_const = salvo;
            sb_add(&sb, h ? " = " : "="); sb_add(&sb, d);
        } else if (p->flag == P_OPCIONAL || p->flag == P_NOMEADO) {
            sb_add(&sb, h ? " = None" : "=None");
        }
    }
    (void)doubles_out;
    return sb.b;
}

static int eh_gerador_ou_async(Node *f) { return f->flag & (F_ASYNC | F_ASYNC_STAR | F_SYNC_STAR); }

/* Gera uma função (de topo, local, método ou anônima) */
static void gerar_funcao(Node *f, int ind, Classe *classe, const char *nome_forcado) {
    Node *ret = f->c[0], *ps = f->c[2], *body = f->c[3];
    int metodo = classe && !(f->flag & F_STATIC);

    Func *novo = calloc(1, sizeof(Func));
    novo->pai = fn;
    novo->classe = classe;
    novo->estatico = classe && (f->flag & F_STATIC);
    novo->eh_async_gen = f->flag & F_ASYNC_STAR;
    novo->tparams = f->c[1];
    novo->params = ps;
    Func *salvo_fn = fn;
    SB *salvo_cur = cur;
    int salvo_ind = ind_stmt;
    char *salvo_rot = rotulo_pendente; rotulo_pendente = NULL;
    fn = novo;
    poe(&novo->nomes_py, "self");
    abre_escopo();
    for (int i = 0; ps && i < ps->n; i++) {
        Node *p = ps->c[i];
        Var *v = declarar(p->s, p->c[0], V_LOCAL, 0);
        (void)v;
    }
    /* assinatura */
    char *params = params_py(ps, 1, metodo, NULL);

    /* corpo em um buffer próprio (os nonlocal/global vêm antes) */
    SB corpo = {0};
    sb_add(&corpo, "");
    cur = &corpo;
    for (int i = 0; ps && i < ps->n; i++) {
        Node *p = ps->c[i];
        if (tipo_eh(p->c[0], "double") || (p->c[0] && p->c[0]->k == N_TYPE && igual(p->c[0]->s, "double"))) {
            Var *v = achar_var(p->s);
            linha(ind + 1, "%s = dbl(%s)", v->py, v->py);
        }
    }
    if (f->flag & F_ABSTRACT) linha(ind + 1, "raise UnimplementedError()");
    else if (f->flag & F_ARROW) {
        ind_stmt = ind + 1;
        marca_atribuicoes(body);
        char *e = e_s(body);
        if (ret && igual(tipo_nome(ret), "void") && !(f->flag & F_ASYNC)) linha(ind + 1, "%s", e);
        else if (tipo_eh(ret, "double") && body->k == N_INT) linha(ind + 1, "return %s.0", body->s);
        else linha(ind + 1, "return %s", e);
    } else {
        size_t antes = corpo.n;
        if (body && body->k == N_BLOCK) for (int i = 0; i < body->n; i++) comando(body->c[i], ind + 1);
        if (f->flag & F_SYNC_STAR && corpo.n == antes) linha(ind + 1, "yield from ()");
        if (corpo.n == antes) linha(ind + 1, "pass");
        if ((f->flag & F_SYNC_STAR) && !strstr(corpo.b, "yield")) linha(ind + 1, "yield from ()");
        if ((f->flag & F_ASYNC_STAR) && !strstr(corpo.b, "yield")) { linha(ind + 1, "return"); linha(ind + 1, "yield"); }
    }
    fecha_escopo();
    cur = salvo_cur;
    fn = salvo_fn;
    ind_stmt = salvo_ind;
    rotulo_pendente = salvo_rot;

    const char *nome = nome_forcado ? nome_forcado : nome_py(f->s);
    if (classe) linha(0, "");
    if (f->flag & F_ASYNC) linha(ind, "@dart_async");
    if (f->flag & F_SYNC_STAR) linha(ind, "@sync_gen");
    if (f->flag & F_ASYNC_STAR) linha(ind, "@async_gen");
    if (classe && (f->flag & F_STATIC)) linha(ind, "@staticmethod");
    char *rh = (eh_gerador_ou_async(f) || !ret) ? NULL : tipo_hint(ret);
    linha(ind, "%sdef %s(%s)%s%s:", (f->flag & (F_ASYNC | F_ASYNC_STAR)) ? "async " : "", nome, params,
          rh ? " -> " : "", rh ? rh : "");
    for (int i = 0; i < novo->globais.n; i++) linha(ind + 1, "global %s", novo->globais.v[i]);
    for (int i = 0; i < novo->nonlocais.n; i++) linha(ind + 1, "nonlocal %s", novo->nonlocais.v[i]);
    sb_add(cur, corpo.b);
}

/* ---------- classes ---------- */

static const char *op_metodo(const char *op, int nparams) {
    if (igual(op, "+")) return "__add__";
    if (igual(op, "-")) return nparams ? "__sub__" : "__neg__";
    if (igual(op, "*")) return "__mul__";
    if (igual(op, "/")) return "__truediv__";
    if (igual(op, "~/")) return "__floordiv__";
    if (igual(op, "%")) return "__mod__";
    if (igual(op, "==")) return "__eq__";
    if (igual(op, "<")) return "__lt__";
    if (igual(op, ">")) return "__gt__";
    if (igual(op, "<=")) return "__le__";
    if (igual(op, ">=")) return "__ge__";
    if (igual(op, "[]")) return "__getitem__";
    if (igual(op, "[]=")) return "__setitem__";
    if (igual(op, "~")) return "__invert__";
    return "__op__";
}

static void registrar_classe(Node *c) {
    Classe *cl = calloc(1, sizeof(Classe));
    cl->nome = dup(c->s);
    cl->no = c;
    cl->eh_enum = c->k == N_ENUM;
    if (c->k == N_CLASS) cl->tparams = filho(c, 4);
    if (c->k == N_CLASS) {
        Node *ext = c->c[0], *impl = c->c[1], *with = c->c[2];
        if (ext && ext->k == N_TYPE) cl->super_ = dup(ext->s);
        for (int i = 0; impl && i < impl->n; i++)
            if (igual(impl->c[i]->s, "Exception")) cl->excecao = 1;
        if (ext && (igual(ext->s, "Error") || igual(ext->s, "Exception"))) cl->excecao = 2;
        for (int i = 0; with && i < with->n; i++) poe(&cl->mixins, with->c[i]->s);
    }
    Node *membros = c->k == N_CLASS ? c->c[3] : c->c[1];
    for (int i = 0; membros && i < membros->n; i++) {
        Node *m = membros->c[i];
        if (m->k == N_DECLS)
            for (int j = 0; j < m->n; j++) novo_membro(cl, m->c[j]->s, M_CAMPO, (m->c[j]->flag & D_STATIC) != 0, m->c[j]->c[0]);
        else if (m->k == N_FUNC && !(m->flag & F_OPERATOR))
            novo_membro(cl, m->s, (m->flag & F_GETTER) ? M_GETTER : (m->flag & F_SETTER) ? M_SETTER : M_METODO,
                        (m->flag & F_STATIC) != 0, m->c[0]);
        else if (m->k == N_CTOR)
            for (int j = 0; m->c[0] && j < m->c[0]->n; j++)
                if (m->c[0]->c[j]->flag2 == PP_THIS && !membro_de(cl, m->c[0]->c[j]->s))
                    novo_membro(cl, m->c[0]->c[j]->s, M_CAMPO, 0, m->c[0]->c[j]->c[0]);
    }
    if (cl->eh_enum) {
        novo_membro(cl, "name", M_CAMPO, 0, NULL);
        novo_membro(cl, "index", M_CAMPO, 0, NULL);
        novo_membro(cl, "values", M_CAMPO, 1, NULL);
        for (int i = 0; i < c->c[0]->n; i++) novo_membro(cl, c->c[0]->c[i]->s, M_CAMPO, 1, NULL);
    }
    cl->prox = classes;
    classes = cl;
}

static Node *tipo_campo(Classe *c, const char *nome) {
    Membro *m = membro_de(c, nome);
    return m ? m->tipo : NULL;
}

/* Corpo de um construtor (unnamed -> __init__, named -> _init_nome) */
static void gerar_construtor(Classe *cl, Node *ctor, int ind, const char *nome_metodo, Node *campos) {
    Node *ps = ctor ? ctor->c[0] : NULL, *inits = ctor ? ctor->c[1] : NULL, *body = ctor ? ctor->c[2] : NULL;

    Func *novo = calloc(1, sizeof(Func));
    novo->pai = fn; novo->classe = cl;
    Func *salvo_fn = fn;
    SB *salvo_cur = cur;
    fn = novo;
    poe(&novo->nomes_py, "self");
    abre_escopo();
    for (int i = 0; ps && i < ps->n; i++)
        if (ps->c[i]->flag2 == PP_NORMAL) declarar(ps->c[i]->s, ps->c[i]->c[0], V_LOCAL, 0);
        else {
            /* this.x / super.x: o parâmetro tem o nome do campo */
            Var *v = calloc(1, sizeof(Var));
            v->dart = dup(ps->c[i]->s); v->py = nome_py(ps->c[i]->s); v->k = V_LOCAL; v->dono = fn;
            v->tipo = ps->c[i]->c[0] ? ps->c[i]->c[0] : tipo_campo(cl, ps->c[i]->s);
            v->prox = esc->vars; esc->vars = v;
        }
    char *params = params_py(ps, 1, 1, NULL);

    SB corpo = {0};
    sb_add(&corpo, "");
    cur = &corpo;
    int i1 = ind + 1;
    for (int i = 0; ps && i < ps->n; i++)
        if (ps->c[i]->flag2 == PP_NORMAL && tipo_eh(ps->c[i]->c[0], "double")) {
            Var *v = achar_var(ps->c[i]->s);
            linha(i1, "%s = dbl(%s)", v->py, v->py);
        }
    /* 1. campos com inicializador (e campos sem valor recebem null) */
    for (int i = 0; campos && i < campos->n; i++) {
        Node *d = campos->c[i];
        if (d->flag & D_STATIC) continue;
        if ((d->flag & D_LATE) && d->c[1]) continue;
        int via_param = 0;
        for (int j = 0; ps && j < ps->n; j++) if (ps->c[j]->flag2 == PP_THIS && igual(ps->c[j]->s, d->s)) via_param = 1;
        for (int j = 0; inits && j < inits->n; j++) if (inits->c[j]->k == N_INIT_FIELD && igual(inits->c[j]->s, d->s)) via_param = 1;
        if (via_param && !d->c[1]) continue;
        ind_stmt = i1;
        int salvo = em_const; if (d->flag & D_CONST) em_const = 1;
        linha(i1, "self.%s = %s", nome_py(d->s), d->c[1] ? valor_para(d->c[0], d->c[1]) : "None");
        em_const = salvo;
    }
    /* 2. parâmetros this.x */
    for (int i = 0; ps && i < ps->n; i++) {
        Node *p = ps->c[i];
        if (p->flag2 != PP_THIS) continue;
        Node *t = p->c[0] ? p->c[0] : tipo_campo(cl, p->s);
        if (t && t->k == N_TYPE && igual(t->s, "double")) linha(i1, "self.%s = dbl(%s)", nome_py(p->s), nome_py(p->s));
        else linha(i1, "self.%s = %s", nome_py(p->s), nome_py(p->s));
    }
    /* 3. lista de inicialização */
    int chamou_super = 0;
    SB super_args = {0};
    sb_add(&super_args, "");
    for (int i = 0; ps && i < ps->n; i++)
        if (ps->c[i]->flag2 == PP_SUPER) {
            if (super_args.n) sb_add(&super_args, ", ");
            if (ps->c[i]->flag >= P_NOMEADO) sb_add(&super_args, fmt("%s=%s", nome_py(ps->c[i]->s), nome_py(ps->c[i]->s)));
            else sb_add(&super_args, nome_py(ps->c[i]->s));
        }
    for (int i = 0; inits && i < inits->n; i++) {
        Node *it = inits->c[i];
        ind_stmt = i1;
        if (it->k == N_INIT_FIELD) {
            Node *t = tipo_campo(cl, it->s);
            linha(i1, "self.%s = %s", nome_py(it->s), valor_para(t, it->c[0]));
        } else if (it->k == N_INIT_SUPER) {
            char *a = args_py(it->c[0]);
            char *todos = super_args.n && *a ? fmt("%s, %s", super_args.b, a) : super_args.n ? super_args.b : a;
            if (it->s) linha(i1, "super()._init_%s(%s)", it->s, todos);
            else linha(i1, "super().__init__(%s)", todos);
            chamou_super = 1;
        } else if (it->k == N_INIT_THIS) {
            if (it->s) linha(i1, "self._init_%s(%s)", it->s, args_py(it->c[0]));
            else linha(i1, "self.__init__(%s)", args_py(it->c[0]));
            chamou_super = 1;
        } else if (it->k == N_INIT_ASSERT) {
            linha(i1, "assert_(%s)", args_py(it->c[0]));
        }
    }
    if (!chamou_super && cl->super_ && achar_classe(cl->super_)) {
        linha(i1, "super().__init__(%s)", super_args.b);
    } else if (!chamou_super && cl->excecao) {
        linha(i1, "Exception.__init__(self)");
    }
    /* argumentos de tipo inferidos pelos argumentos do construtor */
    if (cl->tparams && !cl->eh_enum) {
        SB sb = {0};
        sb_add(&sb, "");
        for (int i = 0; ps && i < ps->n; i++) {
            Node *p = ps->c[i];
            Node *t = p->c[0] ? p->c[0] : tipo_campo(cl, p->s);
            if (!t || t->k != N_TYPE || t->n) continue;
            for (int j = 0; j < cl->tparams->n; j++)
                if (igual(cl->tparams->c[j]->s, t->s) && !strstr(sb.b ? sb.b : "", fmt("'%s'", t->s)))
                    sb_add(&sb, fmt("'%s': runtimeType(%s), ", t->s, nome_py(p->s)));
        }
        linha(i1, "self._targs = {%s}", sb.b);
    }
    /* 4. corpo */
    if (body && body->k == N_BLOCK) for (int i = 0; i < body->n; i++) comando(body->c[i], i1);
    if (corpo.n == 0) linha(i1, "pass");
    fecha_escopo();
    cur = salvo_cur;
    fn = salvo_fn;
    linha(0, "");
    linha(ind, "def %s(%s):", nome_metodo, params);
    for (int i = 0; i < novo->globais.n; i++) linha(ind + 1, "global %s", novo->globais.v[i]);
    for (int i = 0; i < novo->nonlocais.n; i++) linha(ind + 1, "nonlocal %s", novo->nonlocais.v[i]);
    sb_add(cur, corpo.b);
}

static void gerar_classe(Node *c) {
    Classe *cl = achar_classe(c->s);
    Node *membros = c->k == N_CLASS ? c->c[3] : c->c[1];
    int ind = 0;

    /* bases */
    SB bases = {0};
    sb_add(&bases, "");
    for (int i = cl->mixins.n - 1; i >= 0; i--) { if (bases.n) sb_add(&bases, ", "); sb_add(&bases, cl->mixins.v[i]); }
    if (cl->eh_enum) sb_add(&bases, bases.n ? ", DartEnum" : "DartEnum");
    else if (cl->super_ && achar_classe(cl->super_)) { if (bases.n) sb_add(&bases, ", "); sb_add(&bases, cl->super_); }
    else if (cl->excecao == 2 && igual(cl->super_, "Error")) { if (bases.n) sb_add(&bases, ", "); sb_add(&bases, "ErrorBase"); }
    else if (cl->excecao) { if (bases.n) sb_add(&bases, ", "); sb_add(&bases, "DartExceptionBase"); }
    else if (cl->super_ && nome_core(cl->super_)) { if (bases.n) sb_add(&bases, ", "); sb_add(&bases, nome_core(cl->super_)); }
    else if (cl->super_ && (igual(cl->super_, "StateError") || igual(cl->super_, "ArgumentError") ||
                            igual(cl->super_, "FormatException") || igual(cl->super_, "RangeError") ||
                            igual(cl->super_, "UnsupportedError"))) { if (bases.n) sb_add(&bases, ", "); sb_add(&bases, cl->super_); }
    else if (!bases.n) sb_add(&bases, "DartObject");

    linha(ind, "class %s(%s):", cl->nome, bases.b);
    size_t inicio = cur->n;
    if (cl->tparams) {
        SB tp = {0};
        sb_add(&tp, "");
        for (int i = 0; i < cl->tparams->n; i++) sb_add(&tp, fmt("'%s', ", cl->tparams->c[i]->s));
        linha(ind + 1, "_tparams = (%s)", tp.b);
    }

    Node *campos = mk(N_BLOCK, NULL);
    for (int i = 0; membros && i < membros->n; i++) {
        Node *m = membros->c[i];
        if (m->k == N_DECLS) for (int j = 0; j < m->n; j++) add(campos, m->c[j]);
    }

    Func *salvo_fn = fn;
    Func cls_fn = {0};
    cls_fn.pai = fn; cls_fn.classe = cl; cls_fn.estatico = 1;
    fn = &cls_fn;
    abre_escopo();

    /* campos estáticos e campos late (descritores) */
    for (int i = 0; i < campos->n; i++) {
        Node *d = campos->c[i];
        ind_stmt = ind + 1;
        if (d->flag & D_STATIC) {
            int salvo = em_const; if (d->flag & D_CONST) em_const = 1;
            linha(ind + 1, "%s = %s", nome_py(d->s), d->c[1] ? valor_para(d->c[0], d->c[1]) : "None");
            em_const = salvo;
        } else if ((d->flag & D_LATE) && d->c[1]) {
            cls_fn.estatico = 0;
            char *e = e_s(d->c[1]);
            cls_fn.estatico = 1;
            linha(ind + 1, "%s = Late(lambda self: %s)", nome_py(d->s), e);
        }
    }
    fecha_escopo();
    fn = salvo_fn;

    /* construtores */
    Node *sem_nome = NULL, *fabrica = NULL;
    int tem_ctor = 0;
    for (int i = 0; membros && i < membros->n; i++) {
        Node *m = membros->c[i];
        if (m->k != N_CTOR) continue;
        tem_ctor = 1;
        if (m->flag & F_FACTORY) {
            if (!m->s2) fabrica = m;
            continue;
        }
        if (!m->s2) sem_nome = m;
    }
    if (cl->eh_enum) {
        /* enum: __init__(nome, índice, ...) */
        Node *ps = sem_nome ? sem_nome->c[0] : NULL;
        Node *ctor2 = mk(N_CTOR, cl->nome);
        Node *ps2 = mk(N_PARAMS, NULL);
        Node *p1 = mk(N_PARAM, "_nome"); add(p1, NULL); add(p1, NULL);
        Node *p2 = mk(N_PARAM, "_indice"); add(p2, NULL); add(p2, NULL);
        add(ps2, p1); add(ps2, p2);
        junta(ps2, ps);
        add(ctor2, ps2);
        Node *inits = mk(N_INITS, NULL);
        junta(inits, sem_nome ? sem_nome->c[1] : NULL);
        add(ctor2, inits);
        Node *b = mk(N_BLOCK, NULL);
        add(b, mk1(N_EXPRSTMT, NULL, mk2(N_CALL, NULL, mk1(N_MEMBER, "__init__", mk(N_ID, "\001DartEnum")),
                                        add(add(add(mk(N_ARGS, NULL), mk(N_THIS, NULL)), mk(N_ID, "\001_nome")), mk(N_ID, "\001_indice")))));
        if (sem_nome && sem_nome->c[2]) junta(b, sem_nome->c[2]);
        add(ctor2, b);
        Var *v1 = NULL; (void)v1;
        gerar_construtor(cl, ctor2, ind + 1, "__init__", campos);
    } else if (fabrica) {
        /* factory sem nome: __new__ devolve o objeto da fábrica */
        Node *f = mk(N_FUNC, "__new__");
        add(f, NULL); add(f, NULL); add(f, fabrica->c[0]); add(f, fabrica->c[2]);
        f->flag = (fabrica->flag & F_ARROW) | F_STATIC;
        gerar_funcao(f, ind + 1, cl, "_fabrica");
        linha(ind + 1, "def __new__(cls, *a, **k):");
        linha(ind + 2, "if getattr(cls, '_construindo', False):");
        linha(ind + 3, "return object.__new__(cls)");
        linha(ind + 2, "return cls._fabrica(*a, **k)");
        linha(ind + 1, "def __init__(self, *a, **k):");
        linha(ind + 2, "pass");
    } else if (sem_nome || !tem_ctor || campos->n) {
        gerar_construtor(cl, sem_nome, ind + 1, "__init__", campos);
    }
    for (int i = 0; membros && i < membros->n; i++) {
        Node *m = membros->c[i];
        if (m->k != N_CTOR || !m->s2) continue;
        if (m->flag & F_FACTORY) {
            Node *f = mk(N_FUNC, m->s2);
            add(f, NULL); add(f, NULL); add(f, m->c[0]); add(f, m->c[2]);
            f->flag = (m->flag & F_ARROW) | F_STATIC;
            gerar_funcao(f, ind + 1, cl, NULL);
            continue;
        }
        gerar_construtor(cl, m, ind + 1, fmt("_init_%s", m->s2), campos);
        Node *ps = m->c[0];
        Func tmp = {0}; tmp.pai = fn; Func *sf = fn; fn = &tmp;
        abre_escopo();
        for (int j = 0; ps && j < ps->n; j++) declarar(ps->c[j]->s, ps->c[j]->c[0], V_LOCAL, 0);
        char *params = params_py(ps, 0, 0, NULL);
        SB chamada = {0};
        sb_add(&chamada, "");
        for (int j = 0; ps && j < ps->n; j++) {
            if (chamada.n) sb_add(&chamada, ", ");
            char *nm = nome_py(ps->c[j]->s);
            sb_add(&chamada, ps->c[j]->flag >= P_NOMEADO ? fmt("%s=%s", nm, nm) : nm);
        }
        fecha_escopo();
        fn = sf;
        linha(0, "");
        linha(ind + 1, "@classmethod");
        linha(ind + 1, "def %s(cls%s%s):", nome_py(m->s2), *params ? ", " : "", params);
        linha(ind + 2, "cls._construindo = True");
        linha(ind + 2, "obj = cls.__new__(cls)");
        linha(ind + 2, "cls._construindo = False");
        linha(ind + 2, "obj._init_%s(%s)", m->s2, chamada.b);
        linha(ind + 2, "return obj");
    }

    /* métodos, operadores, getters e setters */
    Nomes props = {0};
    int tem_eq = 0, tem_hash = 0;
    for (int i = 0; membros && i < membros->n; i++) {
        Node *m = membros->c[i];
        if (m->k != N_FUNC) continue;
        if (m->flag & F_ABSTRACT) continue;
        if (m->flag & F_OPERATOR) {
            const char *nm = op_metodo(m->s, m->c[2] ? m->c[2]->n : 0);
            if (igual(nm, "__eq__")) tem_eq = 1;
            gerar_funcao(m, ind + 1, cl, nm);
            continue;
        }
        if (m->flag & (F_GETTER | F_SETTER)) {
            if (igual(m->s, "hashCode")) tem_hash = 1;
            const char *pre = (m->flag & F_GETTER) ? "_get_" : "_set_";
            gerar_funcao(m, ind + 1, cl, fmt("%s%s", pre, nome_py(m->s)));
            poe(&props, m->s);
            continue;
        }
        gerar_funcao(m, ind + 1, cl, NULL);
    }
    if (props.n) linha(0, "");
    for (int i = 0; i < props.n; i++) {
        int g = 0, s = 0, est = 0;
        for (int j = 0; j < membros->n; j++) {
            Node *m = membros->c[j];
            if (m->k == N_FUNC && igual(m->s, props.v[i])) {
                if (m->flag & F_GETTER) g = 1;
                if (m->flag & F_SETTER) s = 1;
                if (m->flag & F_STATIC) est = 1;
            }
        }
        char *nm = nome_py(props.v[i]);
        if (est) linha(ind + 1, "%s = classproperty(_get_%s.__func__)", nm, nm);
        else if (g && !s) {
            /* getter herdado com setter na superclasse? usa só o getter */
            linha(ind + 1, "%s = property(_get_%s)", nm, nm);
        } else linha(ind + 1, "%s = property(%s, %s)", nm, g ? fmt("_get_%s", nm) : "None", s ? fmt("_set_%s", nm) : "None");
    }
    if (tem_eq && tem_hash) linha(ind + 1, "def __hash__(self):\n%s        return self.hashCode", "");
    else if (tem_eq) linha(ind + 1, "__hash__ = DartObject.__hash__");
    if (cur->n == inicio) linha(ind + 1, "pass");
    linha(0, "");

    /* valores do enum */
    if (cl->eh_enum) {
        Node *vals = c->c[0];
        SB lista = {0};
        sb_add(&lista, "");
        for (int i = 0; i < vals->n; i++) {
            Node *v = vals->c[i];
            char *a = v->n ? args_py(v->c[0]) : strdup("");
            linha(0, "%s.%s = %s('%s', %d%s%s)", cl->nome, nome_py(v->s), cl->nome, v->s, i, *a ? ", " : "", a);
            if (i) sb_add(&lista, ", ");
            sb_add(&lista, fmt("%s.%s", cl->nome, nome_py(v->s)));
        }
        linha(0, "%s.values = const_list([%s])", cl->nome, lista.b);
        linha(0, "");
    }
}

/* ============================================================
 * 7. Programa
 * ============================================================ */

Node *analisar_expressao(const char *texto, int linha_) { return analisar_texto(texto, linha_); }

static Node *analisar_texto(const char *texto, int linha_) {
    /* reaproveita o léxico, o pré-processamento e o parser para ${...} */
    Tok *salvo = malloc(ntoks * sizeof(Tok) + 1);
    int salvo_n = ntoks;
    memcpy(salvo, toks, ntoks * sizeof(Tok));
    Node *salva_raiz = raiz;
    tokens_reset();
    tokens_add(START_EXPR, NULL, linha_);
    lexer_ler_texto(texto, linha_);
    tokens_preprocessar();
    yyparse();
    Node *e = raiz;
    raiz = salva_raiz;
    tokens_reset();
    for (int i = 0; i < salvo_n; i++) tokens_add(salvo[i].t, salvo[i].s, salvo[i].line);
    free(salvo);
    return e;
}

static int inicializador_literal(Node *e) {
    if (!e) return 1;
    if (eh_literal_simples(e)) return 1;
    if (e->k == N_LIST || e->k == N_BRACE || e->k == N_RECORD) {
        for (int i = 0; i < e->n; i++) {
            Node *x = e->c[i];
            if (x->k == N_PAIR) { if (!inicializador_literal(x->c[0]) || !inicializador_literal(x->c[1])) return 0; }
            else if (x->k == N_NAMEDARG) { if (!inicializador_literal(x->c[0])) return 0; }
            else if (!inicializador_literal(x)) return 0;
        }
        return 1;
    }
    if (e->k == N_CONST) return inicializador_literal(e->c[0]);
    if (e->k == N_BINOP || e->k == N_UNOP) {
        for (int i = 0; i < e->n; i++) if (!inicializador_literal(e->c[i])) return 0;
        return 1;
    }
    if (e->k == N_STRCAT) return 1;
    return 0;
}

static void coletar_async(Node *n) {
    if (!n) return;
    if (n->k == N_FUNC && n->s && (n->flag & F_ASYNC)) poe(&funcoes_async, n->s);
    for (int i = 0; i < n->n; i++) coletar_async(n->c[i]);
}

void gerar_python(Node *prog, FILE *out, const char *origem) {
    coletar_async(prog);
    memset(&modulo_fn, 0, sizeof(modulo_fn));
    modulo_fn.modulo = 1;
    fn = &modulo_fn;
    cur = &modulo_saida;
    sb_add(cur, "");
    abre_escopo();

    /* 1ª passada: registra nomes de topo, classes e typedefs */
    int tem_main = 0, main_args = 0;
    for (int i = 0; i < prog->n; i++) {
        Node *t = prog->c[i];
        if (t->k == N_CLASS || t->k == N_ENUM) registrar_classe(t);
        else if (t->k == N_TYPEDEF) {
            if (t->c[0] && t->c[0]->k == N_FTYPE) poe(&typedefs_funcao, t->s);
        } else if (t->k == N_FUNC) {
            Var *v = declarar(t->s, NULL, V_FUNC, 0);
            poe(&modulo_fn.nomes_py, v->py);
            if (igual(t->s, "main")) { tem_main = 1; main_args = t->c[2] && t->c[2]->n; }
        }
    }
    for (int i = 0; i < prog->n; i++) {
        Node *t = prog->c[i];
        if (t->k == N_CLASS || t->k == N_ENUM) {
            Var *v = declarar(t->s, NULL, V_CLASSE, 0);
            poe(&modulo_fn.nomes_py, v->py);
        }
    }
    /* as variáveis de topo também são visíveis em todas as funções */
    for (int i = 0; i < prog->n; i++) {
        Node *t = prog->c[i];
        if (t->k != N_DECLS) continue;
        for (int j = 0; j < t->n; j++) {
            Var *v = declarar(t->c[j]->s, t->c[j]->c[0], V_LOCAL, 0);
            poe(&modulo_fn.nomes_py, v->py);
        }
    }

    /* 2ª passada: gera o código. Constantes literais vêm primeiro (podem ser
       valores padrão de parâmetros); depois classes e funções; por fim as
       demais variáveis de topo. */
    for (int i = 0; i < prog->n; i++) {
        Node *t = prog->c[i];
        if (t->k != N_DECLS) continue;
        for (int j = 0; j < t->n; j++) {
            Node *d = t->c[j];
            if (!inicializador_literal(d->c[1])) continue;
            int salvo = em_const; if (d->flag & D_CONST) em_const = 1;
            Var *v = achar_var(d->s);
            linha(0, "%s = %s", v->py, d->c[1] ? valor_para(d->c[0], d->c[1]) : "None");
            em_const = salvo;
        }
    }
    if (cur->n) linha(0, "");
    for (int i = 0; i < prog->n; i++) {
        Node *t = prog->c[i];
        ind_stmt = 0;
        if (t->k == N_CLASS || t->k == N_ENUM) { linha(0, ""); gerar_classe(t); }
        else if (t->k == N_FUNC) { linha(0, ""); gerar_funcao(t, 0, NULL, NULL); linha(0, ""); }
        else if (t->k == N_EXTENSION) erro(t, "extension methods não são suportados");
    }
    int teve = 0;
    for (int i = 0; i < prog->n; i++) {
        Node *t = prog->c[i];
        if (t->k != N_DECLS) continue;
        for (int j = 0; j < t->n; j++) {
            Node *d = t->c[j];
            if (inicializador_literal(d->c[1])) continue;
            if (!teve) { linha(0, ""); teve = 1; }
            ind_stmt = 0;
            int salvo = em_const; if (d->flag & D_CONST) em_const = 1;
            Var *v = achar_var(d->s);
            linha(0, "%s = %s", v->py, valor_para(d->c[0], d->c[1]));
            em_const = salvo;
        }
    }
    if (tem_main) {
        linha(0, "");
        linha(0, "if __name__ == '__main__':");
        linha(0, main_args ? "    run_main(main, sys.argv[1:])" : "    run_main(main)");
    }

    fprintf(out, "# Gerado por dart2py a partir de %s\n", origem);
    fprintf(out, "from __future__ import annotations\n\n");
    fprintf(out, "import sys\n");
    fprintf(out, "from typing import Callable\n\n");
    fprintf(out, "from dart_rt import *\n\n");
    /* remove linhas em branco repetidas */
    char *s = modulo_saida.b;
    int brancos = 0;
    for (char *p = s; *p;) {
        char *fim = strchr(p, '\n');
        size_t l = fim ? (size_t)(fim - p) : strlen(p);
        int vazio = 1;
        for (size_t i = 0; i < l; i++) if (p[i] != ' ') vazio = 0;
        if (vazio) brancos++; else brancos = 0;
        if (brancos <= 2) { fwrite(p, 1, l, out); fputc('\n', out); }
        if (!fim) break;
        p = fim + 1;
    }
}

extern const char *RUNTIME_PY;

void escrever_runtime(const char *caminho_saida) {
    char *dir = strdup(caminho_saida);
    char *barra = strrchr(dir, '/');
    char *destino = barra ? (barra[1] = 0, fmt("%sdart_rt.py", dir)) : strdup("dart_rt.py");
    FILE *f = fopen(destino, "w");
    if (!f) { perror(destino); return; }
    fputs(RUNTIME_PY, f);
    fclose(f);
}
