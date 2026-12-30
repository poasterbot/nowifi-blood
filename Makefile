BLOOD ?= blood
BIN := bin/nowifi

.PHONY: check test lint build release smoke clean

check:
	$(BLOOD) check

test:
	$(BLOOD) test

lint:
	$(BLOOD) lint

build:
	mkdir -p bin
	$(BLOOD) build nowifi.main -o $(BIN)

release: build
	sh scripts/build-release.sh

smoke: build
	sh scripts/smoke.sh

clean:
	rm -rf bin dist
