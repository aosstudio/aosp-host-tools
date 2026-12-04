include locks/aosp.mk

PYTHON ?= python3
BUILD_JOBS ?= 8
NATIVE_GROUPS := bootstrap generators
GROUPS := $(NATIVE_GROUPS) java
HOST_ARCH ?= $(shell uname -m)
HOST_LIBC ?= gnu
HOST_TRIPLET := $(HOST_ARCH)-linux-$(HOST_LIBC)
RUST_TRIPLET := $(HOST_ARCH)-unknown-linux-$(HOST_LIBC)
GO_ARCH := $(if $(filter aarch64,$(HOST_ARCH)),arm64,amd64)
PROTOC_ARCH := $(if $(filter aarch64,$(HOST_ARCH)),aarch_64,$(HOST_ARCH))
GO_ASSET := go1.25.4.linux-$(GO_ARCH).tar.gz
PROTOC_ASSET := protoc-4.33.5-linux-$(PROTOC_ARCH).exe
package_name = aosstudio-aosp-host-tools-$(1)-$(AOSP_VERSION)$(if $(filter $(1),$(NATIVE_GROUPS)),-$(HOST_TRIPLET))
BOOTSTRAP_PACKAGE := $(call package_name,bootstrap)
JDK_ASSET := aosstudio-jdk-21.0.13.1-2-$(HOST_TRIPLET).tar.gz
BUILD_COMMON_PYTHON := $(abspath build-common/python)
export PYTHON BOOTSTRAP_PACKAGE GO_ASSET JDK_ASSET PROTOC_ASSET RUST_TRIPLET SOURCE_DATE_EPOCH
export HOST_ARCH HOST_LIBC HOST_TRIPLET
export PYTHONPATH := $(BUILD_COMMON_PYTHON)$(if $(PYTHONPATH),:$(PYTHONPATH))
export PYTHONDONTWRITEBYTECODE := 1

.PHONY: check fetch build verify package-name $(addprefix build-,$(GROUPS)) $(addprefix verify-,$(GROUPS))

check: check-scripts
	$(PYTHON) -m json.tool locks/inputs.json >/dev/null

fetch:
	$(PYTHON) scripts/inputs.py $(GROUPS)

build: build-bootstrap
	$(MAKE) build-generators build-java

verify: verify-bootstrap verify-generators verify-java

package-name:
	@printf '%s.tar.gz\n' '$(call package_name,$(GROUP))'

$(addprefix build-,$(GROUPS)): build-%:
	bash scripts/build.sh '$*' '$(BUILD_JOBS)' '$(call package_name,$*)'

$(addprefix verify-,$(GROUPS)): verify-%:
	bash scripts/verify.sh '$*' '$(call package_name,$*)'

check-scripts: export MYPYPATH := $(BUILD_COMMON_PYTHON)$(if $(MYPYPATH),:$(MYPYPATH))
include build-common/mk/check.mk
