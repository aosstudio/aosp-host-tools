"""Fetch locked inputs and stage a clean AOSP source tree for a build group."""

import argparse
from collections.abc import Iterable
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
from os import environ
from pathlib import Path
import tarfile
from typing import NotRequired, TypedDict, cast

from build_common.fetch import fetch_verified, sha256_file


ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "out/inputs"


class Download(TypedDict):
    url: str
    sha256: str
    license: str
    scopes: NotRequired[list[str]]
    hosts: NotRequired[list[str]]


class Source(Download):
    path: str
    strip: int


class Group(TypedDict):
    source: dict[str, Source]
    tool: dict[str, Download]


def groups() -> dict[str, Group]:
    return cast(dict[str, Group], json.loads((ROOT / "locks/inputs.json").read_text()))


def tree_digest(path: Path) -> str:
    # Gitiles repacks immutable trees with variable archive headers.
    entries: dict[str, tuple[str, int, str]] = {}
    with tarfile.open(path) as archive:
        for entry in archive:
            if entry.name in entries:
                raise ValueError(f"Duplicate source entry: {entry.name}")
            stream = archive.extractfile(entry) if entry.isfile() else None
            content = entry.linkname
            if stream is not None:
                with stream:
                    content = sha256(stream.read()).hexdigest()
            entries[entry.name] = (entry.type.decode("ascii"), entry.mode, content)
    return sha256(
        json.dumps(entries, sort_keys=True, separators=(",", ":")).encode()
    ).hexdigest()


def fetch(kind: str, name: str, record: Download, *, normalize: bool = False) -> None:
    fetch_verified(
        CACHE / kind / name,
        record["url"],
        record["sha256"],
        checksum=tree_digest if normalize else sha256_file,
    )


def stage_members(
    entries: Iterable[tarfile.TarInfo], prefix: str, strip: int
) -> Iterable[tarfile.TarInfo]:
    for entry in entries:
        parts = Path(entry.name).parts[strip:]
        if parts:
            link = entry.linkname
            if entry.islnk():
                link = str(Path(prefix).joinpath(*Path(link).parts[strip:]))
            yield entry.replace(name=str(Path(prefix).joinpath(*parts)), linkname=link)


def prepare(group_names: list[str], source: Path | None) -> None:
    locked = groups()
    projects: dict[str, Source] = {}
    tools: dict[str, Download] = {}
    for group in group_names:
        projects.update(locked[group]["source"])
        tools.update(locked[group]["tool"])
    # Keep Gitiles archive generation below the burst that returned HTTP 503 in CI.
    with ThreadPoolExecutor(max_workers=2) as pool:
        jobs = [
            pool.submit(fetch, "source", name, entry, normalize=True)
            for name, entry in projects.items()
        ]
        for job in jobs:
            job.result()
    with ThreadPoolExecutor(max_workers=6) as pool:
        host = environ.get("HOST_TRIPLET", "x86_64-linux-gnu")
        jobs = [
            pool.submit(fetch, "tool", name, entry)
            for name, entry in tools.items()
            if "hosts" not in entry or host in entry["hosts"]
        ]
        for job in jobs:
            job.result()
    if source is None:
        return
    for name, entry in projects.items():
        with tarfile.open(CACHE / "source" / name) as archive:
            archive.extractall(
                source,
                stage_members(archive, entry["path"], entry["strip"]),
                filter="data",
            )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("groups", nargs="+", choices=tuple(groups()))
    parser.add_argument("--source", type=Path)
    parser.add_argument("--jars")
    args = parser.parse_args()
    if args.jars:
        for group in args.groups:
            for name, record in groups()[group]["tool"].items():
                if name.endswith(".jar") and args.jars in record.get("scopes", []):
                    print(CACHE / "tool" / name)
        return
    prepare(args.groups, args.source)


if __name__ == "__main__":
    main()
