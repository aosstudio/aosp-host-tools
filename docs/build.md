# Build AOSP host tools

Build natively on Linux x86-64 or ARM64 using the corresponding digest-pinned Debian 13 image for glibc or Alpine 3.24.4 image for musl from AOSStudio JDK. Native tools target the x86-64 or ARMv8-A baseline. The source lock selects projects from the AOSP Android 17.0.0 r1 manifest. The build uses the published AOSStudio JDK for the host ABI, the upstream Go and Rust toolchains, and the distribution's Clang 21.

Install the build dependencies in Debian 13. In a container with a root shell, omit `sudo`.

```sh
sudo apt-get update
sudo apt-get install --yes --no-install-recommends ca-certificates curl git python3
sudo bash scripts/install-debian-deps.sh generators
```

Run the build from the repository root with Python 3.12 or later.

```sh
git submodule update --init
make build
make verify
```

For musl, install dependencies with `sh scripts/install-alpine-deps.sh` and pass `HOST_LIBC=musl` to the Make targets.

`BUILD_JOBS` controls native compiler parallelism. `make fetch` verifies and populates the cache before a build. Each build group uses the same entry point independently. Run `make build-bootstrap` before `make build-generators` or `make build-java`. Both use tools from its staged archive.

| Group | Package contents |
| --- | --- |
| `bootstrap` | `soong_ui`, `release-config`, `mk2rbc`, `rbcrun`, `ckati`, Android Ninja, Toybox, `sbox`, `soong_zip`, `merge_zips`, `zipsync` |
| `generators` | `aconfig`, `aconfig-to-metalava-flags`, AOSP 17 `aapt2` |
| `java` | Metalava, Turbine, `sdkparcelables`, launchers and runtime code |

Find the group archives under `out/dist/`. Native archives carry a host triplet suffix. The Java archive bundles upstream dependencies, including the JNA libraries that select a native implementation at runtime. Each archive contains its applicable licenses and notices. Set `JAVA_HOME` to the extracted AOSStudio JDK when using the Java launchers. The flag-to-Metalava launcher uses the host Python Protobuf package. Nightly publishes the archives under their original filenames.

The build uses the locked AOSP manifest commit's committer timestamp from [the AOSP version lock](../locks/aosp.mk) for package archives, the Python ZIP application and the intermediate JARs. The upstream JAR merge tool applies its own fixed entry timestamp to the packaged Java archives. Update the commit timestamp when updating the manifest version. Rebuild with the same host dependencies and locked inputs to compare archive digests.

The native build reads the public `cp2a` release configuration and compiles the resource flag library used by AAPT2. The standalone Cargo recipe uses the qualified Linux dependency graph. When invoking the packaged `soong_ui` directly, set `GOROOT` to the locked Go distribution. Soong bootstraps `soong_build` in the consumer's source tree so that its project-specific Blueprint modules and plugins are included.

The checks exercise the released configuration, the Kati/Ninja handoff, Soong ZIP actions, AAPT2 resource compilation and linking, Metalava's PSI and Turbine models, and Parcelable discovery. The SDK platform project consumes the host tools to build and package its API 37 platform.
