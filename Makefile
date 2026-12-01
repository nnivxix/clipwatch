BINARY  = clipwatch
SOURCES = clipwatch.swift
SWIFTC  = swiftc
FLAGS   = -O -parse-as-library -framework Cocoa

all: $(BINARY)

$(BINARY): $(SOURCES)
	$(SWIFTC) $(FLAGS) -o $(BINARY) $(SOURCES)

run: $(BINARY)
	./$(BINARY)

dry: $(BINARY)
	./$(BINARY) --dry-run

clean:
	rm -f $(BINARY)

.PHONY: all run dry clean
