# Build all batch programs with GnuCOBOL (cobc 3.x)
COBC     ?= cobc
COBFLAGS ?= -x -Wall -I copybooks
PROGRAMS  = TXNVALID TXNSORT ACCTPOST DAILYRPT
BINS      = $(addprefix bin/,$(PROGRAMS))

all: $(BINS)

bin/%: src/%.cbl copybooks/*.cpy
	@mkdir -p bin
	$(COBC) $(COBFLAGS) -o $@ $<

run: all
	./run_batch.sh

test: all
	./tests/run_tests.sh

clean:
	rm -rf bin work tests/work

.PHONY: all run test clean
