CC ?= cc
CFLAGS ?= -O2 -Wall -Wextra
USB_CFLAGS := $(shell pkg-config --cflags libusb-1.0)
USB_LIBS := $(shell pkg-config --libs libusb-1.0)

all: fp-probe

fp-probe: fp-probe.c
	$(CC) $(CFLAGS) $(USB_CFLAGS) -o $@ $< $(USB_LIBS)

clean:
	rm -f fp-probe

.PHONY: all clean
