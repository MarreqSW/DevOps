"""Install a digest-verified, bounded archive of regular operation files."""

import gzip
import hashlib
import io
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import tarfile
import tempfile

MAX_ARCHIVE = 2 * 1024 * 1024
MAX_EXPANDED = 8 * 1024 * 1024
MEMBER = re.compile(r"[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*")


def package_files(archive, digest, roots):
    if not re.fullmatch(r"[a-f0-9]{64}", digest):
        raise ValueError("invalid operations package digest")
    with archive.open("rb") as stream:
        compressed = stream.read(MAX_ARCHIVE + 1)
    if len(compressed) > MAX_ARCHIVE or hashlib.sha256(compressed).hexdigest() != digest:
        raise ValueError("operations package size or digest mismatch")
    with gzip.GzipFile(fileobj=io.BytesIO(compressed)) as stream:
        expanded = stream.read(MAX_EXPANDED + 1)
    if len(expanded) > MAX_EXPANDED:
        raise ValueError("operations package exceeds the extraction limit")
    files = {}
    with tarfile.open(fileobj=io.BytesIO(expanded), mode="r:") as package:
        for member in package:
            parts = PurePosixPath(member.name).parts
            if (not member.isfile() or member.pax_headers or len(parts) != 2
                    or parts[0] not in roots or not MEMBER.fullmatch(parts[1])
                    or "/".join(parts) != member.name or member.name in files
                    or member.mode not in (0o644, 0o755)):
                raise ValueError(f"invalid operations package member: {member.name!r}")
            files[member.name] = (package.extractfile(member).read(), member.mode & 0o700)
    if not files:
        raise ValueError("empty operations package")
    return files


def install_package(store, digest, archive, roots, required):
    files = package_files(archive, digest, roots)
    if not required <= files.keys():
        raise ValueError("operations package is missing required files")
    destination = store / digest
    if destination.exists() or destination.is_symlink():
        if destination.is_symlink() or not destination.is_dir():
            raise ValueError("invalid installed operations package directory")
        for root in roots:
            directory = destination / root
            if directory.is_symlink() or not directory.is_dir():
                raise ValueError("invalid installed operations package layout")
            if {str(path.relative_to(destination)) for path in directory.iterdir()} != {
                name for name in files if name.startswith(root + "/")
            }:
                raise ValueError("installed operations package has unexpected files")
        if {path.name for path in destination.iterdir()} != roots | {"archive.tar.gz"}:
            raise ValueError("installed operations package has unexpected entries")
        for name, (content, mode) in files.items():
            path = destination / name
            if (not stat.S_ISREG(path.lstat().st_mode)
                    or stat.S_IMODE(path.stat().st_mode) != mode or path.read_bytes() != content):
                raise ValueError(f"installed operations package file changed: {name}")
        return destination
    with tempfile.TemporaryDirectory(prefix=".stage-", dir=store) as temporary:
        stage = Path(temporary) / "package"
        stage.mkdir(mode=0o700)
        for root in roots:
            (stage / root).mkdir(mode=0o700)
        for name, (content, mode) in files.items():
            path = stage / name
            path.write_bytes(content)
            path.chmod(mode)
        shutil.copyfile(archive, stage / "archive.tar.gz")
        (stage / "archive.tar.gz").chmod(0o600)
        os.rename(stage, destination)
    return destination
