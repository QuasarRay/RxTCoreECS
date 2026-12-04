#!/usr/bin/env python3
"""Download the published RxTCoreECS source and paper; fail if source cannot be established."""
import hashlib
import json
import pathlib
import subprocess
import shutil
import sys
import tarfile
import time
import urllib.error
import urllib.request
import zipfile

ROOT = pathlib.Path.cwd()
OUT = ROOT / "upstream"
RAW = OUT / "downloads"
SOURCE = OUT / "source"
PAPER = OUT / "paper"
RECORD = "21942004"
DOI = "10.1145/3839467"
for p in (RAW, SOURCE, PAPER):
    p.mkdir(parents=True, exist_ok=True)

def get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={
        "User-Agent": "RxTCoreECS migration reproducibility workflow",
        "Accept": "*/*",
    })
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=90) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code not in (429, 500, 502, 503, 504) or attempt == 3:
                raise
            print(f"RETRY: HTTP {error.code} from {url} ({attempt + 1}/4)", file=sys.stderr)
        except urllib.error.URLError as error:
            if attempt == 3:
                raise
            print(f"RETRY: network error from {url}: {error} ({attempt + 1}/4)", file=sys.stderr)
        time.sleep(2 ** attempt)
    raise RuntimeError("download retries exhausted")

def safe_dest(root: pathlib.Path, name: str) -> pathlib.Path:
    rel = pathlib.PurePosixPath(name.replace("\\", "/"))
    if rel.is_absolute() or ".." in rel.parts:
        raise ValueError(f"unsafe archive member: {name}")
    dest = (root / str(rel)).resolve()
    if not dest.is_relative_to(root.resolve()):
        raise ValueError(f"unsafe destination: {name}")
    return dest

def unpack(path: pathlib.Path) -> None:
    if path.name.endswith(".zip"):
        with zipfile.ZipFile(path) as archive:
            for member in archive.infolist():
                dest = safe_dest(SOURCE, member.filename)
                if member.is_dir():
                    dest.mkdir(parents=True, exist_ok=True)
                else:
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    with archive.open(member) as reader, dest.open("wb") as writer:
                        shutil.copyfileobj(reader, writer)
    elif path.name.endswith((".tar", ".tar.gz", ".tgz")):
        with tarfile.open(path) as archive:
            for member in archive:
                if not member.isfile() and not member.isdir():
                    raise ValueError(f"archive contains special member: {member.name}")
                dest = safe_dest(SOURCE, member.name)
                if member.isdir():
                    dest.mkdir(parents=True, exist_ok=True)
                else:
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    with archive.extractfile(member) as reader, dest.open("wb") as writer:
                        shutil.copyfileobj(reader, writer)
    elif path.name.endswith(".7z"):
        tool = shutil.which("7z") or shutil.which("7zz")
        if not tool:
            raise RuntimeError("7z extractor not installed")
        listing = subprocess.run([tool, "l", "-slt", str(path)], check=True,
                                 capture_output=True, text=True).stdout
        in_files = False
        for line in listing.splitlines():
            if line.startswith("----------"):
                in_files = True
            elif in_files and line.startswith("Path = "):
                safe_dest(SOURCE, line.removeprefix("Path = "))
        subprocess.run([tool, "x", "-y", f"-o{SOURCE}", str(path)], check=True,
                       capture_output=True, text=True)
    elif path.suffix == ".v":
        shutil.copy2(path, SOURCE / path.name)

def main() -> int:
    url = f"https://zenodo.org/api/records/{RECORD}"
    try:
        record = json.loads(get(url))
    except (urllib.error.URLError, ValueError) as error:
        print(f"BLOCKED: Cannot obtain or parse published source record {url}: {error}", file=sys.stderr)
        return 2
    (OUT / "zenodo-record.json").write_text(json.dumps(record, indent=2))
    files = record.get("files", [])
    if not files:
        print("BLOCKED: Zenodo record has no files.", file=sys.stderr)
        return 2

    provenance = []
    for item in files:
        name = pathlib.Path(item.get("key", "")).name
        link = item.get("links", {}).get("self") or item.get("links", {}).get("content")
        if not name or not link:
            continue
        destination = RAW / name
        try:
            payload = get(link)
        except urllib.error.URLError as error:
            raise RuntimeError(f"failed to retrieve published file {name}: {error}") from error
        checksum = item.get("checksum", "")
        if checksum:
            alg, sep, expected = checksum.partition(":")
            if sep and alg in hashlib.algorithms_available:
                actual = hashlib.new(alg, payload).hexdigest()
                if actual.lower() != expected.lower():
                    raise ValueError(f"checksum mismatch for {name}: {alg}")
        destination.write_bytes(payload)
        provenance.append({"name": name, "url": link, "sha256": hashlib.sha256(payload).hexdigest()})
        if name.endswith((".zip", ".tar", ".tar.gz", ".tgz", ".7z", ".v")):
            unpack(destination)
        if name.lower().endswith(".pdf") and payload.startswith(b"%PDF"):
            shutil.copy2(destination, PAPER / name)
    (OUT / "provenance.json").write_text(json.dumps(provenance, indent=2))

    source_files = list(SOURCE.rglob("*.v"))
    if not source_files:
        print("BLOCKED: No Rocq .v source files found in the published archive.", file=sys.stderr)
        return 3
    if not list(PAPER.glob("*.pdf")):
        paper_url = f"https://dl.acm.org/doi/pdf/{DOI}"
        try:
            payload = get(paper_url)
            if not payload.startswith(b"%PDF"):
                raise ValueError("publisher did not return PDF bytes")
            (PAPER / "RxTCoreECS.pdf").write_bytes(payload)
        except (urllib.error.URLError, ValueError) as error:
            print(f"WARNING: Paper unavailable from publisher: {error}", file=sys.stderr)
            (PAPER / "DOWNLOAD_FAILED.txt").write_text(f"{paper_url}\n{error}\n")
    print(f"Fetched {len(provenance)} source artifact(s) with {len(source_files)} Rocq file(s).")
    print(f"Paper PDFs: {len(list(PAPER.glob('*.pdf')))}")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:
        print(f"BLOCKED: upstream acquisition failed: {error}", file=sys.stderr)
        sys.exit(4)
