SWIFTC ?= swiftc
TARGET ?= $(shell uname -m)-apple-macosx12.0
FLAGS = -target $(TARGET) -module-cache-path .build/module-cache
CORE = $(filter-out Sources/main.swift,$(wildcard Sources/*.swift))

.PHONY: all test clean
all: .build/app-copy-check

.build:
	mkdir -p $@

.build/app-copy-check: $(CORE) Sources/main.swift Makefile | .build
	$(SWIFTC) $(FLAGS) -O $(CORE) Sources/main.swift -o $@

.build/tests: $(CORE) Tests/main.swift Makefile | .build
	$(SWIFTC) $(FLAGS) $(CORE) Tests/main.swift -o $@

test: .build/app-copy-check .build/tests
	.build/tests
	/bin/bash Tests/cli.sh .build/app-copy-check

clean:
	rm -rf .build
