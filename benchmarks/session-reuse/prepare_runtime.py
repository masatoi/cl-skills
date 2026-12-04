"""Stage pinned dependency source and an installed Quicklisp distribution."""

import argparse
import json
import shutil
import subprocess
from pathlib import Path

DEPENDENCIES = {
    "cl-mcp": "73a93d072e4eb52063309f7c0532c9329a5ba3ab",
    "cl-spec": "87c90fc884501d2754c7e306cfaef93c2e624c64",
}
DIST_VERSION = "2024-10-12"
CODEX_VERSION = "codex-cli 0.174.0"


def stage(output, sources, quicklisp, codex):
    codex = codex.resolve(strict=True)
    version = subprocess.check_output([codex, "--version"], text=True).strip()
    if version != CODEX_VERSION:
        raise ValueError(f"Expected {CODEX_VERSION}, got {version}")
    dist = quicklisp / "dists" / "quicklisp"
    distinfo = (dist / "distinfo.txt").read_text()
    if f"\nversion: {DIST_VERSION}\n" not in distinfo:
        raise ValueError(f"Expected Quicklisp distribution {DIST_VERSION}")
    output.mkdir()
    shutil.copy2(codex, output / "codex")
    shutil.copy2(codex.with_name("codex-code-mode-host"), output)
    for name, archive_source in sources.items():
        destination = output / name
        destination.mkdir()
        archive = subprocess.check_output(["git", "-C", archive_source, "archive", DEPENDENCIES[name]])
        subprocess.run(["tar", "-x", "-C", destination], input=archive, check=True)
    local_ql = output / "quicklisp"
    local_dist = local_ql / "dists" / "quicklisp"
    local_dist.mkdir(parents=True)
    (local_ql / "local-projects").mkdir()
    for name in ("asdf.lisp", "setup.lisp", "client-info.sexp"):
        shutil.copy2(quicklisp / name, local_ql)
    shutil.copytree(quicklisp / "quicklisp", local_ql / "quicklisp")
    for path in dist.iterdir():
        if path.is_file():
            shutil.copy2(path, local_dist)
    software = local_dist / "software"
    software.mkdir()
    for line in (dist / "releases.txt").read_text().splitlines():
        if line and not line.startswith("#"):
            release = line.split()[5]
            if (dist / "software" / release).is_dir():
                shutil.copytree(dist / "software" / release, software / release, symlinks=True)
    if (dist / "installed").is_dir():
        shutil.copytree(dist / "installed", local_dist / "installed")
    versions = {**DEPENDENCIES, "quicklisp": DIST_VERSION, "codex": version}
    (output / "versions.json").write_text(json.dumps(versions, indent=2) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("output", "cl_mcp", "cl_spec", "quicklisp", "codex"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    stage(args.output, {"cl-mcp": args.cl_mcp, "cl-spec": args.cl_spec},
          args.quicklisp, args.codex)
