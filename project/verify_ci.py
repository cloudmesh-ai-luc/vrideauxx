import json
import re
import sys
from urllib.request import Request, urlopen

API = "https://api.github.com/repos/cloudmesh-ai-luc/vrideauxx"

REQUIRED_STEPS = [
    "Secret Scanning - Gitleaks",
    "Python Static Analysis - Ruff",
    "Application Unit Tests",
    "Dockerfile Linting - Hadolint",
    "Build Docker Image",
    "Vulnerability Scanning - Trivy",
    "Offline AI Inference Integration Test",
]


def get_json(path):
    request = Request(
        f"{API}/{path}",
        headers={
            "Accept": "application/vnd.github+json",
            "User-Agent": "secure-ai-devops",
            "X-GitHub-Api-Version": "2022-11-28",
        },
    )

    with urlopen(request, timeout=30) as response:
        return json.load(response)


def verify(sha):
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise RuntimeError("A full commit SHA is required.")

    runs = get_json(
        "actions/workflows/ci.yml/runs"
        f"?head_sha={sha}&event=push&per_page=100"
    )["workflow_runs"]

    matching = [
        run for run in runs
        if run["head_sha"] == sha
        and run["event"] == "push"
    ]

    if not matching:
        raise RuntimeError("No matching CI run found.")

    run = max(matching, key=lambda item: item["id"])
    print(f"CI run: {run['html_url']}")

    if run["status"] != "completed":
        raise RuntimeError("CI has not completed.")

    if run["conclusion"] != "success":
        raise RuntimeError("CI did not pass.")

    jobs = get_json(
        f"actions/runs/{run['id']}/jobs?filter=latest"
    )["jobs"]

    job = next(
        (
            item for item in jobs
            if item["name"] == "security-and-build"
            and item["conclusion"] == "success"
        ),
        None,
    )

    if job is None:
        raise RuntimeError("Required CI job did not pass.")

    steps = {
        step["name"]: step["conclusion"]
        for step in job["steps"]
    }

    for step in REQUIRED_STEPS:
        if steps.get(step) != "success":
            raise RuntimeError(f"Required check failed: {step}")

        print(f"PASS: {step}")

    print(f"CI approval verified for {sha}")


if __name__ == "__main__":
    try:
        verify(sys.argv[1])
    except (RuntimeError, OSError, ValueError, KeyError,
            IndexError, TypeError) as exc:
        sys.exit(f"DEPLOYMENT BLOCKED: {exc}")
