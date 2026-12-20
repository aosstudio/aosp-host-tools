include locks/aosp.mk

PYTHON ?= python3
BUILD_JOBS ?= 8
NATIVE_GROUPS := bootstrap generators
GROUPS := $(NATIVE_GROUPS) java
GO_ASSET := go1.25.4.linux-amd64.tar.gz
PROTOC_ASSET := protoc-4.33.5-linux-x86_64.exe

package_name = aosstudio-aosp-host-tools-$(1)-$(AOSP_VERSION)$(if $(filter $(1),$(NATIVE_GROUPS)),-x86_64-linux-gnu)
BOOTSTRAP_PACKAGE := $(call package_name,bootstrap)
JDK_ASSET := aosstudio-jdk-21.0.13.1-2-x86_64-linux-gnu.tar.gz
BUILD_COMMON_PYTHON := $(abspath build-common/python)
export PYTHON BOOTSTRAP_PACKAGE GO_ASSET JDK_ASSET PROTOC_ASSET SOURCE_DATE_EPOCH
export PYTHONPATH := $(BUILD_COMMON_PYTHON)$(if $(PYTHONPATH),:$(PYTHONPATH))
export PYTHONDONTWRITEBYTECODE := 1

.PHONY: check check-build-host fetch build verify package-name $(addprefix build-,$(GROUPS)) $(addprefix verify-,$(GROUPS))

check: check-scripts
	$(PYTHON) -m json.tool locks/inputs.json >/dev/null

fetch:
	$(PYTHON) scripts/inputs.py $(GROUPS)

build: build-bootstrap
	$(MAKE) build-generators build-java

verify: verify-bootstrap verify-generators verify-java

package-name:
	@printf '%s.tar.gz\n' '$(call package_name,$(GROUP))'

.PHONY: release-metadata
release-metadata:
	@printf 'version=%s\n' '$(AOSP_VERSION)' >> "$$GITHUB_OUTPUT"
	@printf '%s\n' 'assets<<EOF' $(foreach group,$(GROUPS),'$(call package_name,$(group)).tar.gz') EOF >> "$$GITHUB_OUTPUT"

check-build-host:
	@test "$$(uname -sm)" = 'Linux x86_64' && getconf GNU_LIBC_VERSION >/dev/null || \
		{ printf '%s\n' 'Use Debian x86-64 with glibc for AOSP Host Tools.' >&2; exit 1; }

$(addprefix build-,$(GROUPS)): build-%: check-build-host
	bash scripts/build.sh '$*' '$(BUILD_JOBS)' '$(call package_name,$*)'

$(addprefix verify-,$(GROUPS)): verify-%: check-build-host
	bash scripts/verify.sh '$*' '$(call package_name,$*)'

check-scripts: export MYPYPATH := $(BUILD_COMMON_PYTHON)$(if $(MYPYPATH),:$(MYPYPATH))
include build-common/mk/check.mk
