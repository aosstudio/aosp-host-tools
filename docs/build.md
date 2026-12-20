# Build AOSP host tools

Build on Linux x86-64 using the digest-pinned Debian 13 glibc image from AOSStudio JDK. Native tools target the x86-64 baseline. The source lock selects projects from the AOSP Android 17.0.0 r1 manifest. The build uses the published AOSStudio JDK, the upstream Go and Rust toolchains, and Debian's Clang 21.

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

## Build groups

`BUILD_JOBS` controls native compiler parallelism. `make fetch` verifies and populates the cache before a build. Each build group uses the same entry point independently. Run the bootstrap build before the generators or Java build. Both use tools from the staged bootstrap archive.

| Group | Package contents |
| --- | --- |
| `bootstrap` | `soong_ui`, `release-config`, `mk2rbc`, `rbcrun`, `ckati`, Android Ninja, Toybox, `sbox`, `soong_zip`, `merge_zips`, `zipsync` |
| `generators` | `aconfig`, `aconfig-to-metalava-flags`, AOSP 17 `aapt2` |
| `java` | Metalava, Turbine, `sdkparcelables`, launchers and runtime code |

Find the group archives under `out/dist/`. The two native archives carry the `x86_64-linux-gnu` suffix. The shared Java archive bundles upstream dependencies, including the JNA libraries that select a native implementation at runtime. Each archive contains its applicable licenses and notices. Set `JAVA_HOME` to the extracted AOSStudio JDK when using the Java launchers. The flag-to-Metalava launcher uses Debian's Python Protobuf package. Nightly publishes the archives under their original filenames.

The build uses the locked AOSP manifest commit's committer timestamp from [the AOSP version lock](../locks/aosp.mk) for package archives, the Python ZIP application and the intermediate JARs. The upstream JAR merge tool applies its own fixed entry timestamp to the packaged Java archives. Update the commit timestamp when updating the manifest version. Rebuild with the same host dependencies and locked inputs to compare archive digests.

The native build reads the public `cp2a` release configuration and compiles the resource flag library used by AAPT2. The standalone Cargo recipe uses a pinned dependency graph. When invoking the packaged `soong_ui` directly, set `GOROOT` to the locked Go distribution. Soong bootstraps `soong_build` in the consumer's source tree so that its project-specific Blueprint modules and plugins are included.

The checks exercise the released configuration, the Kati/Ninja handoff, Soong ZIP actions, AAPT2 resource compilation and linking, Metalava's PSI and Turbine models, and Parcelable discovery. The SDK platform project consumes the host tools to build and package its API 37 platform.

## GitHub Actions

Run [Build](../.github/workflows/build.yml) manually. It builds the bootstrap archive, then uses it to build the generators and shared Java archives in separate Debian x86-64 jobs. Successful runs on `main` publish all three archives to Nightly.

Run [Release](../.github/workflows/release.yml) on `main` with a positive build revision starting at `1`. It copies all three Nightly archives unchanged to a single tag using the locked AOSP version, for example `v17.0.0_r1-1`. Use a new revision if the bytes change.
