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

## macOS

Build on Apple Silicon with Xcode 27.2 (27B52) and Python 3.13. Set `DEVELOPER_DIR` if Xcode is installed outside `/Applications/Xcode_27.2.app`. The ARM64 and x86-64 archives target macOS 12. Building the Intel packages uses the ARM64 bootstrap tools, JDK, Go compiler and Rust compiler.

```sh
brew install cmake gnu-sed gnu-tar make ninja
python3 -m venv out/python-env
. out/python-env/bin/activate
python -m pip install protobuf==6.33.5
git submodule update --init
gmake build-bootstrap build-generators
gmake verify-bootstrap verify-generators
gmake build-bootstrap build-generators HOST_ARCH=x86_64
gmake verify-bootstrap verify-generators HOST_ARCH=x86_64
```

Run the ARM64 bootstrap build before building either generators package. The verifier checks the Mach-O architecture and minimum deployment version. Install Rosetta on Apple Silicon to run the Intel packages' runtime checks. The same Java archive is used across the Linux and macOS targets.

## Build groups

`BUILD_JOBS` controls native compiler parallelism. `make fetch` verifies and populates the cache before a build. Each build group uses the same entry point independently. Run the bootstrap build before the generators or Java build. Both use tools from the staged bootstrap archive.

| Group | Package contents |
| --- | --- |
| `bootstrap` | `soong_ui`, `release-config`, `mk2rbc`, `rbcrun`, `ckati`, Android Ninja, Toybox, `sbox`, `soong_zip`, `merge_zips`, `zipsync` |
| `generators` | `aconfig`, `aconfig-to-metalava-flags`, AOSP 17 `aapt2` |
| `java` | Metalava, Turbine, `sdkparcelables`, launchers and runtime code |

Find the group archives under `out/dist/`. Native archives carry a host triplet suffix. The Java archive bundles upstream dependencies, including the JNA libraries that select a native implementation at runtime. Each archive contains its applicable licenses and notices. Set `JAVA_HOME` to the extracted AOSStudio JDK when using the Java launchers. The flag-to-Metalava launcher uses the host Python Protobuf package. Nightly publishes the archives under their original filenames.

The build uses the locked AOSP manifest commit's committer timestamp from [the AOSP version lock](../locks/aosp.mk) for package archives, the Python ZIP application and the intermediate JARs. The upstream JAR merge tool applies its own fixed entry timestamp to the packaged Java archives. Update the commit timestamp when updating the manifest version. Rebuild with the same host dependencies and locked inputs to compare archive digests.

The native build reads the public `cp2a` release configuration and compiles the resource flag library used by AAPT2. The standalone Cargo recipe uses a pinned dependency graph. When invoking the packaged `soong_ui` directly, set `GOROOT` to the locked Go distribution. Soong bootstraps `soong_build` in the consumer's source tree so that its project-specific Blueprint modules and plugins are included.

The checks exercise the released configuration, the Kati/Ninja handoff, Soong ZIP actions, AAPT2 resource compilation and linking, Metalava's PSI and Turbine models, and Parcelable discovery. The SDK platform project consumes the host tools to build and package its API 37 platform.

## GitHub Actions

Run the Build workflow manually and select the host ABIs to build. Only `x86_64-linux-gnu` is checked by default. Check `all` to build every ABI regardless of the individual selections. Selecting `x86_64-macos` also builds the ARM64 bootstrap tools needed for cross-compilation. The shared Java archive is built when `x86_64-linux-gnu` is selected. Successful runs on `main` publish the selected ABI archives and the Java archive when built. [Build workflow](../.github/workflows/build.yml)
