#!/usr/bin/env python3
"""Add release checks to the ordinary master build for a merged release PR."""

import json
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def command(*args: str) -> str:
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def pull_number_from_commit_message(message: str) -> int | None:
    match = re.search(r"\(#([0-9]+)\)\s*$", message.splitlines()[0])
    if match:
        return int(match.group(1))
    match = re.search(r"^Merge pull request #([0-9]+) ", message)
    if match:
        return int(match.group(1))
    return None


def pull_candidates(commit: str) -> list[dict]:
    pulls = json.loads(command("gh", "api", f"repos/neucine/cyna/commits/{commit}/pulls"))
    if pulls:
        return pulls

    # GitHub does not consistently list squash-merged commits through the
    # commit-to-PR endpoint, even though the PR records that commit SHA.
    details = json.loads(command("gh", "api", f"repos/neucine/cyna/commits/{commit}"))
    number = pull_number_from_commit_message(details["commit"]["message"])
    if number is not None:
        pull = json.loads(command("gh", "api", f"repos/neucine/cyna/pulls/{number}"))
        if pull.get("merge_commit_sha") == commit:
            return [pull]

    # A custom squash message may omit the pull number. Search recently updated
    # closed PRs and require the exact merge commit SHA to avoid ambiguity.
    pages = json.loads(command(
        "gh", "api", "--paginate", "--slurp",
        "repos/neucine/cyna/pulls?state=closed&base=master&sort=updated&direction=desc&per_page=100",
    ))
    return [
        pull
        for page in pages
        for pull in page
        if pull.get("merge_commit_sha") == commit
    ]


def main() -> None:
    if os.environ.get("BUILDKITE_BRANCH") != "master":
        raise SystemExit("release detection requires master")
    commit = os.environ["BUILDKITE_COMMIT"]
    if command("git", "rev-parse", "HEAD") != commit:
        raise SystemExit("checkout differs from Buildkite commit")
    matches = [pr for pr in pull_candidates(commit) if pr.get("merged_at") and pr.get("merge_commit_sha") == commit
               and pr["base"]["ref"] == "master"
               and re.fullmatch(r"release/v[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.]+)?", pr["head"]["ref"])]
    if not matches:
        print("No merged release PR at this commit; ordinary checks only.")
        return
    if len(matches) != 1:
        raise SystemExit("expected exactly one merged release PR")
    pr = matches[0]
    version = pr["head"]["ref"].removeprefix("release/v")
    if command("python3", ".buildkite/scripts/current-version.py") != version:
        raise SystemExit("merged release PR version differs from build.zig")
    command("buildkite-agent", "meta-data", "set", "release_version", version)
    command("buildkite-agent", "meta-data", "set", "release_mode", "full")
    command("buildkite-agent", "meta-data", "set", "release_pr", str(pr["number"]))
    subprocess.run(["buildkite-agent", "pipeline", "upload", ".buildkite/merged-release.yml"], cwd=ROOT, check=True)
    print(f"Added Cyna {version} release checks for merged PR #{pr['number']} at {commit}")


if __name__ == "__main__":
    main()
