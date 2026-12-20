CFLAGS  ?= -O2 -Wall -Wextra -pedantic
PREFIX  ?= $(HOME)

all: beepbox

beepbox: beepbox.c
	$(CC) $(CFLAGS) -o $@ beepbox.c

install: beepbox
	install -d $(PREFIX)/bin
	install -m 755 beepbox $(PREFIX)/bin/beepbox

clean:
	rm -f beepbox

.PHONY: all install clean
