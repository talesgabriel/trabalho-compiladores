/* ast.h - árvore sintática abstrata (AST) do dart2py */
#ifndef AST_H
#define AST_H

typedef enum {
    /* ---- declarações ---- */
    N_PROGRAM, N_TYPEDEF, N_FUNC, N_PARAMS, N_PARAM, N_TPARAMS, N_TPARAM,
    N_CLASS, N_CTOR, N_INITS, N_INIT_FIELD, N_INIT_SUPER, N_INIT_THIS, N_INIT_ASSERT,
    N_ENUM, N_ENUMVAL, N_EXTENSION, N_FIELD,
    /* ---- tipos ---- */
    N_TYPE, N_FTYPE, N_RTYPE, N_TYPES,
    /* ---- comandos ---- */
    N_BLOCK, N_DECLS, N_VARDECL, N_PATDECL, N_EXPRSTMT, N_EMPTY,
    N_IF, N_IFCASE, N_WHILE, N_DOWHILE, N_FOR, N_FORIN, N_FORVAR,
    N_SWITCH, N_CASE, N_DEFAULT, N_BREAK, N_CONTINUE, N_RETURN,
    N_TRY, N_CATCH, N_RETHROW, N_YIELD, N_LABELED, N_ASSERT,
    /* ---- expressões ---- */
    N_INT, N_DOUBLE, N_STRING, N_STRCAT, N_BOOL, N_NULL, N_ID, N_THIS, N_SUPER,
    N_LIST, N_BRACE, N_PAIR, N_SPREAD, N_CFOR, N_CIF, N_RECORD,
    N_LAMBDA, N_BINOP, N_UNOP, N_PREINC, N_POSTINC, N_ASSIGN, N_TERNARY,
    N_IS, N_AS, N_CALL, N_ARGS, N_NAMEDARG, N_MEMBER, N_INDEX, N_NOTNULL,
    N_CASCADE, N_CSELF, N_THROW, N_SWITCHE, N_ARM, N_TYPEINST, N_CONST,
    /* ---- padrões (Dart 3) ---- */
    P_CONST, P_IDENT, P_VAR, P_WILD, P_REL, P_OR, P_AND, P_CAST, P_NULLCHECK,
    P_NULLASSERT, P_RECORD, P_FIELD, P_LIST, P_REST, P_MAP, P_ENTRY, P_OBJECT,
    N__FIM
} Kind;

/* flags de funções / métodos */
#define F_ARROW      0x0001   /* corpo "=> expr" */
#define F_ASYNC      0x0002
#define F_ASYNC_STAR 0x0004
#define F_SYNC_STAR  0x0008
#define F_STATIC     0x0010
#define F_GETTER     0x0020
#define F_SETTER     0x0040
#define F_OPERATOR   0x0080
#define F_ABSTRACT   0x0100   /* sem corpo */
#define F_CONST      0x0200
#define F_FACTORY    0x0400

/* flags de declarações de variáveis e campos */
#define D_VAR    0x01
#define D_FINAL  0x02
#define D_CONST  0x04
#define D_LATE   0x08
#define D_STATIC 0x10

/* tipos de parâmetro */
enum { P_POSICIONAL = 0, P_OPCIONAL = 1, P_NOMEADO = 2, P_NOMEADO_REQ = 3 };
/* parâmetro de construtor: this.x / super.x (campo flag2) */
enum { PP_NORMAL = 0, PP_THIS = 1, PP_SUPER = 2 };

/* flags de classe */
#define C_ABSTRACT 0x01
#define C_SEALED   0x02
#define C_MIXIN    0x04

typedef struct Node {
    Kind k;
    char *s;        /* nome, operador ou texto do literal */
    char *s2;       /* texto auxiliar (nome de construtor, variável do stack trace...) */
    int flag;
    int flag2;
    int line;
    int n, cap;
    struct Node **c;
} Node;

extern int linha_atual;

Node *mk(Kind k, const char *s);
Node *add(Node *pai, Node *filho);           /* devolve o pai */
Node *mk1(Kind k, const char *s, Node *a);
Node *mk2(Kind k, const char *s, Node *a, Node *b);
Node *mk3(Kind k, const char *s, Node *a, Node *b, Node *c);
Node *mk4(Kind k, const char *s, Node *a, Node *b, Node *c, Node *d);
Node *mk5(Kind k, const char *s, Node *a, Node *b, Node *c, Node *d, Node *e);
Node *junta(Node *destino, Node *origem);   /* acrescenta os filhos de origem */
Node *filho(Node *n, int i);                 /* NULL se não existir */
const char *nome_kind(Kind k);
void ast_print(Node *n, int nivel);

extern Node *raiz;
extern const char *arquivo_atual;

#endif
