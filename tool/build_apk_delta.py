"""Build an optional File-by-File delta between signed APKs."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

APK = "MEShUp-android-release.apk"
UPSTREAM = "50ca40a3de7983392a383ed3cc7b48e25f1b69b3"
CLI = "com.google.archivepatcher.tools.FileByFileTool"
MAX_APK = 300 * 1024 * 1024
MAX_BASE = 64 * 1024 * 1024
MAX_PATCH = 32 * 1024 * 1024


def run(*command):
    subprocess.run(command, check=True)


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def release_version(tag):
    match = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)(?:-beta\.(\d+))?", tag)
    if match is None:
        return None
    major, minor, patch, beta = match.groups()
    return (beta is not None, tuple(map(int, (major, minor, patch, beta or "0"))))


def previous_asset(repository, tag):
    current = release_version(tag)
    if current is None:
        return None
    data = subprocess.check_output(
        ["gh", "api", "--paginate", "--slurp",
         f"repos/{repository}/releases?per_page=100"],
        text=True,
        encoding="utf-8",
    )
    candidates = []
    for page in json.loads(data):
        for release in page:
            version = release_version(release["tag_name"])
            if (version is None or release["draft"]
                    or release["prerelease"] != current[0]
                    or version[0] != current[0] or version[1] >= current[1]):
                continue
            for asset in release["assets"]:
                digest = asset.get("digest") or ""
                if (asset["name"] == APK and 0 < asset["size"] <= MAX_BASE
                        and re.fullmatch(r"sha256:[0-9a-f]{64}", digest)):
                    candidates.append((version[1], release["tag_name"], digest[7:]))
    return max(candidates, default=None)


def build_tool(directory):
    upstream = directory / "archive-patcher"
    run("git", "init", "-q", str(upstream))
    run("git", "-C", str(upstream), "fetch", "--depth=1", "--no-tags",
        "https://github.com/google/archive-patcher.git", UPSTREAM)
    run("git", "-C", str(upstream), "checkout", "--detach", "FETCH_HEAD")
    classes = directory / "classes"
    classes.mkdir()
    sources = []
    for module in ("shared", "generator", "applier", "explainer", "tools"):
        sources.extend((upstream / module / "src/main/java").rglob("*.java"))
    run("javac", "--release", "8", "-d", str(classes), *map(str, sources))
    return classes


def generate(old, target, tool, output, directory):
    if not 0 < old.stat().st_size <= MAX_BASE or not 0 < target.stat().st_size <= MAX_APK:
        print("Skipping delta: APK exceeds updater limits")
        return
    base_hash = sha(old)
    target_hash = sha(target)
    if base_hash == target_hash:
        return
    raw = directory / "delta.raw"
    restored = directory / "restored.apk"
    compressed = directory / "delta.gz"
    cli = ["java", "-Xmx2g", "-cp", str(tool), CLI]
    run(*cli, "--generate", "--old", str(old), "--new", str(target),
        "--patch", str(raw), "--dfobsl", "67108864", "--trl", "33554432")
    with raw.open("rb") as source, compressed.open("wb") as stream:
        with gzip.GzipFile(filename="", mode="wb", fileobj=stream, mtime=0) as destination:
            shutil.copyfileobj(source, destination)
    patch_size = compressed.stat().st_size
    if patch_size > MAX_PATCH or patch_size >= target.stat().st_size:
        print("Skipping delta: patch exceeds the download limit or offers no savings")
        return
    # Verify the compressed artifact itself before it becomes publicly selectable.
    raw.unlink()
    with gzip.open(compressed, "rb") as source, raw.open("wb") as destination:
        shutil.copyfileobj(source, destination)
    run(*cli, "--apply", "--old", str(old), "--new", str(restored), "--patch", str(raw))
    if sha(restored) != target_hash:
        raise ValueError("Restored APK differs from the signed target")
    name = f"meshup-from-{base_hash}-{target_hash}.patch.gz"
    final = output / name
    pending = final.with_suffix(".tmp")
    shutil.copyfile(compressed, pending)
    pending.replace(final)
    print(f"{name}: {final.stat().st_size} bytes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--repo")
    parser.add_argument("--tag")
    parser.add_argument("--base", type=Path)
    parser.add_argument("--tool", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="meshup-delta-") as temp:
        directory = Path(temp)
        old = args.base
        if old is None:
            if not args.repo or not args.tag:
                parser.error("--repo and --tag are required when --base is omitted")
            previous = previous_asset(args.repo, args.tag)
            if previous is None:
                print("Skipping delta: no earlier same-channel APK with published SHA-256")
                return
            _, tag, digest = previous
            old = directory / APK
            run("gh", "release", "download", tag, "--repo", args.repo,
                "--pattern", APK, "--output", str(old))
            if sha(old) != digest:
                raise ValueError("Previous APK differs from GitHub asset digest")
        generate(old, args.target, args.tool or build_tool(directory), args.output, directory)


if __name__ == "__main__":
    main()
