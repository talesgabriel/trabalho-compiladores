# Makefile do dart2py: transpilador Dart -> Python (Flex + Bison + C)
# Etapa 2: análise léxica e sintática
CC      = gcc
CFLAGS  = -Wall -Wno-unused-function -Wno-unused-but-set-variable -O1 -g -Isrc -Ibuild
BIN     = dart2py

OBJS = build/parser.tab.o build/lex.flx.o build/tokens.o build/ast.o build/main.o

all: $(BIN)

$(BIN): $(OBJS)
	$(CC) $(CFLAGS) -o $@ $(OBJS)

build:
	mkdir -p build

build/parser.tab.c build/parser.tab.h: src/parser.y | build
	bison -d -Wno-counterexamples -o build/parser.tab.c src/parser.y

build/lex.flx.c: src/lexer.l build/parser.tab.h | build
	flex -o build/lex.flx.c src/lexer.l

build/%.o: build/%.c
	$(CC) $(CFLAGS) -c $< -o $@

build/%.o: src/%.c src/ast.h build/parser.tab.h | build
	$(CC) $(CFLAGS) -c $< -o $@

test: $(BIN)
	@./testes/rodar.sh

clean:
	rm -rf build $(BIN)

.PHONY: all test clean
