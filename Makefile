# uknod — edge-core build/deploy
#
# One-command pipeline. Everything derives from ROOT so it works from anywhere.
#
#   make fetch      clone xray-core @ PIN into src/
#   make build      produce bin/edge.core (rename + camouflage + de-brand)
#   make verify     fingerprint gate (brand tokens must be 0)
#   make image      build the generic image from the root Dockerfile
#                   (multi-stage: builds from source, works on any PaaS)
#   make run        build + run locally with a random UUID
#   make image-a    build the static-stealth image (pre-built binary, ws)
#   make image-b    build the shape-correct image (pre-built binary, xhttp)
#   make test       real-traffic e2e over ws and xhttp
#   make clean
#
# Pin these for reproducibility:
PIN      ?= 919d0ae
UPSTREAM ?= https://github.com/XTLS/Xray-core
MOD      ?= gitlab.com/orph/edge-core
IMAGE    ?= edge:generic
BUSYBOX  ?= busybox:1.36-musl@sha256:3c6ae8008e2c2eedd141725c30b20d9c36b026eb796688f88205845ef17aa213

ROOT := $(patsubst %/,%,$(dir $(realpath $(firstword $(MAKEFILE_LIST)))))
GO   := go
export PIN UPSTREAM MOD

.PHONY: fetch build verify image run image-a image-b test clean

fetch:
	PIN=$(PIN) UPSTREAM=$(UPSTREAM) bash $(ROOT)/build/fetch_src.sh

build:
	PIN=$(PIN) MOD=$(MOD) bash $(ROOT)/build/build.sh

verify:
	bash $(ROOT)/test/verify.sh

# Generic image: builds everything from source inside Docker (no host go/docker
# prerequisite beyond docker itself). This is the image every PaaS builds.
image:
	docker build -t $(IMAGE) $(ROOT)

run: image
	docker run --rm -it -p $${PORT:-8080}:$${PORT:-8080} \
		-e PORT=$${PORT:-8080} -e BIND=0.0.0.0 \
		-e UUID=$$(cat /proc/sys/kernel/random/uuid) $(IMAGE)

image-a:
	docker build -f $(ROOT)/A/Dockerfile --build-arg BUSYBOX=$(BUSYBOX) -t edge:a $(ROOT)

image-b:
	docker build -f $(ROOT)/B/Dockerfile --build-arg BUSYBOX=$(BUSYBOX) -t edge:b $(ROOT)

test:
	bash $(ROOT)/test/e2e.sh --transport ws
	bash $(ROOT)/test/e2e.sh --transport xhttp

clean:
	rm -rf $(ROOT)/work $(ROOT)/bin
