include locks/aosp.mk

PYTHON ?= python3
BUILD_JOBS ?= 8
NATIVE_GROUPS := bootstrap generators
GROUPS := $(NATIVE_GROUPS) java
HOST_OS ?= $(if $(filter Darwin,$(shell uname -s)),macos,linux)
HOST_ARCH ?= $(subst arm64,aarch64,$(shell uname -m))
HOST_LIBC ?= gnu
GO_TARGET_ARCH := $(if $(filter aarch64,$(HOST_ARCH)),arm64,amd64)

ifeq ($(HOST_OS),macos)
HOST_TRIPLET := $(HOST_ARCH)-macos
BUILD_TRIPLET := aarch64-macos
RUST_TRIPLET := $(HOST_ARCH)-apple-darwin
RUST_HOST_TRIPLET := aarch64-apple-darwin
GO_ASSET := go1.25.4.darwin-arm64.tar.gz
PROTOC_ASSET := protoc-4.33.5-osx-aarch_64.exe
MACOS_ARCH := $(subst aarch64,arm64,$(HOST_ARCH))
MACOS_XCODE_VERSION := 27.2
MACOS_XCODE_BUILD := 27B52
MACOSX_DEPLOYMENT_TARGET := 12.0
export MACOS_ARCH MACOS_XCODE_VERSION MACOS_XCODE_BUILD MACOSX_DEPLOYMENT_TARGET
else
HOST_TRIPLET := $(HOST_ARCH)-linux-$(HOST_LIBC)
BUILD_TRIPLET := $(HOST_TRIPLET)
RUST_TRIPLET := $(HOST_ARCH)-unknown-linux-$(HOST_LIBC)
RUST_HOST_TRIPLET := $(RUST_TRIPLET)
GO_ASSET := go1.25.4.linux-$(GO_TARGET_ARCH).tar.gz
PROTOC_ARCH := $(if $(filter aarch64,$(HOST_ARCH)),aarch_64,$(HOST_ARCH))
PROTOC_ASSET := protoc-4.33.5-linux-$(PROTOC_ARCH).exe
endif

package_name = aosstudio-aosp-host-tools-$(1)-$(AOSP_VERSION)$(if $(filter $(1),$(NATIVE_GROUPS)),-$(or $(2),$(HOST_TRIPLET)))
BOOTSTRAP_PACKAGE := $(call package_name,bootstrap,$(BUILD_TRIPLET))
JDK_ASSET := aosstudio-jdk-21.0.13.1-2-$(BUILD_TRIPLET).tar.gz
BUILD_COMMON_PYTHON := $(abspath build-common/python)
export PYTHON BOOTSTRAP_PACKAGE GO_TARGET_ARCH GO_ASSET JDK_ASSET PROTOC_ASSET
export HOST_OS HOST_ARCH HOST_LIBC HOST_TRIPLET RUST_HOST_TRIPLET RUST_TRIPLET SOURCE_DATE_EPOCH
export PYTHONPATH := $(BUILD_COMMON_PYTHON)$(if $(PYTHONPATH),:$(PYTHONPATH))
export PYTHONDONTWRITEBYTECODE := 1

.PHONY: check fetch build verify package-name $(addprefix build-,$(GROUPS)) $(addprefix verify-,$(GROUPS))

check: check-scripts
	$(PYTHON) -m json.tool locks/inputs.json >/dev/null

fetch:
	$(PYTHON) scripts/inputs.py $(GROUPS)

build: build-bootstrap
ifneq ($(BUILD_TRIPLET),$(HOST_TRIPLET))
	$(MAKE) build-bootstrap HOST_ARCH=aarch64
endif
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
