
# Secure AI-Powered REST Microservice with Automated DevSecOps Pipeline

> A production-inspired, end-to-end CI/CD pipeline demonstrating modern DevSecOps practices, software supply-chain security, and automated cloud deployment.

## Project Overview
This project demonstrates how cloud infrastructure, artificial intelligence and DevSecOps can be integrated into a small, reproducible service. Rather than building a complex application, the emphasis is on the lifecycle of a REST microservice: validating source changes, identifying security vulnerabilities before deployment, deploying an approved revision to cloud infrastructure, and monitoring the running service.

## Project Objectives
The application accepts text and returns a sentiment classification (`POSITIVE` or `NEGATIVE`) and the model's confidence. A pretrained DistilBERT model runs locally inside the Docker image using ONNX Runtime. Cloudmesh CMX manages the Jetstream2 VM; GitHub Actions performs CI, and a local deployment script checks CI approval before deploying over SSH. Nginx, UptimeRobot and Discord provide restricted external monitoring and failure reporting.

The final implementation was merged into `main` through [PR #6](https://github.com/cloudmesh-ai-luc/vrideauxx/pull/6). All seven required CI stages passed for implementation commit [`f3d5eab`](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/f3d5eab6612b6ce07da9afd0771dffa120753c1b). End-to-end cloud deployment was demonstrated on November 28; monitoring and final repository integration were validated on November 29. This is a non-production academic proof of concept.


## Architecture Overview

### Development and deployment workflow

<!-- comp488-evidence:architecture-ci:start -->
![CI checks and manually initiated, commit-gated deployment](images/architecture-ci.svg)

*CI checks and manually initiated, commit-gated deployment.*
<!-- comp488-evidence:architecture-ci:end -->

```text
Developer workstation
  make check -> commit / push / pull request
                       |
                       v
             GitHub Actions CI
             1. Gitleaks secret scanning
             2. Ruff static analysis
             3. Pytest unit tests
             4. Hadolint Dockerfile linting
             5. Docker image build
             6. Trivy vulnerability scan
             7. Offline AI inference test
                       |
              +--------+--------+
              |                 |
            FAILURE          SUCCESS
              |                 |
              v                 v
       Discord CI alert   Local deployment command
       (non-PR events)      verify_ci.py checks SHA
       Deployment blocked       |
                                v
                       Cloudmesh CMX discovers VM
                                |
                       SSH / committed source archive
                                |
                                v
                        Jetstream2 Ubuntu VM
                     Build commit-tagged image
                     Offline inference validation
                     Replace container + health check
                     Validate live inference
                     Attempt rollback on failure
```

The deployment command is manually initiated. A successful merge or CI run does not itself trigger cloud deployment. The gate checks the exact requested Git commit's push-triggered CI run and its required steps before connecting to the VM.

### Runtime and monitoring architecture

<!-- comp488-evidence:architecture-runtime:start -->
![Restricted runtime access, external liveness monitoring and alerts](images/architecture-runtime.svg)

*Restricted runtime access, external liveness monitoring and alerts.*
<!-- comp488-evidence:architecture-runtime:end -->

```text
Developer (trusted SSH access)
             |
             v
   +------------------- Jetstream2 VM -------------------+
   |                                                      |
   |  SSH tunnel --> 127.0.0.1:8000                        |
   |                      |                               |
   |              Hardened Docker container               |
   |              FastAPI + ONNX Runtime                  |
   |              DistilBERT model (CPU)                   |
   |                      ^                               |
   |                      | GET /health                   |
   |                Nginx reverse proxy                   |
   |                TCP 80, /health only                  |
   |                Monitoring IPv4 allowlist             |
   +----------------------^-------------------------------+
                          |
               Jetstream2 security group
                          |
                    UptimeRobot
                 HEAD /health, every 5 min
                          |
                Down / recovery events
                          v
                    Discord channel
                          ^
                          |
                  GitHub Actions CI alerts
```

Port 8000 is bound to the VM's loopback interface and is not opened in the cloud firewall. Incoming IPv4 HTTP connections are permitted to Nginx on port 80; Nginx restricts `/health` to localhost and UptimeRobot's published IPv4 addresses. All other proxy paths return HTTP 404. The external endpoint carries only non-sensitive liveness information over HTTP.

### AI request data flow

<!-- comp488-evidence:architecture-inference:start -->
![Input validation, offline model inference and JSON response](images/architecture-inference.svg)

*Input validation, offline model inference and JSON response.*
<!-- comp488-evidence:architecture-inference:end -->

```text
POST /analyze?text=...
        |
        v
FastAPI input validation (1-2000 characters; nonblank)
        |
        v
Tokenizer (maximum 512 tokens)
        |
        v
DistilBERT ONNX inference on CPU
        |
        v
Softmax -> label and rounded confidence
        |
        v
Structured JSON response
```

## Technology stack and repository layout

| Layer | Technology | Purpose |
|---|---|---|
| Application | Python 3.11, FastAPI, Uvicorn | REST endpoints |
| AI | DistilBERT SST-2, ONNX Runtime, Tokenizers, NumPy | Local CPU inference |
| Infrastructure | Cloudmesh CMX, Jetstream2, Ubuntu 24.04 | VM provisioning and lifecycle management |
| Container | Docker, Docker Compose | Packaging and runtime configuration |
| CI | GitHub Actions, GNU Make | Automated and local validation |
| Quality | Ruff, Pytest, Hadolint | Python analysis, tests and Dockerfile linting |
| Security | Gitleaks, Trivy, SHA256 | Secret scanning, vulnerability detection, model integrity |
| Observability | Docker health checks, Nginx, UptimeRobot, Discord | Liveness, availability and alerting |
| Documentation | MkDocs Material | Project documentation |

The demonstrated VM was named `secure-ai-devops`, with flavor `m3.small`, two vCPUs and 6 GB RAM. A GPU was not needed for the selected model.

| Repository file | Role |
|---|---|
| [`project/main.py`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/main.py) | REST API and inference logic |
| [`project/test_main.py`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/test_main.py) | Eight application unit tests |
| [`project/Dockerfile`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/Dockerfile) | Application and model image |
| [`project/docker-compose.yml`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/docker-compose.yml) | Declarative container configuration |
| [`Makefile`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/Makefile) | Local Ruff and Pytest checks |
| [`.github/workflows/ci.yml`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/.github/workflows/ci.yml) | CI pipeline and Discord failure reporting |
| [`project/verify_ci.py`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/verify_ci.py) | Commit-level CI approval verification |
| [`project/deploy.sh`](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/deploy.sh) | CI-gated cloud deployment |
| [`project/monitoring/`](https://github.com/cloudmesh-ai-luc/vrideauxx/tree/main/project/monitoring) | Nginx configuration and setup automation |


## REST API and AI implementation

| Endpoint | Method | Behavior |
|---|---|---|
| `/health` | GET | Returns HTTP 200 with `{"status":"healthy"}` |
| `/analyze?text=...` | POST | Returns model name, sentiment and confidence |
| `/docs` | GET | Interactive OpenAPI documentation, available through private access |

Missing, empty, whitespace-only or oversized input returns HTTP 422. Inference errors are converted to HTTP 503 with a generic error message. The server logs the exception type rather than returning the internal exception to the client.

The [pretrained model](https://huggingface.co/distilbert/distilbert-base-uncased-finetuned-sst-2-english) is downloaded during the Docker build from a pinned model revision. The ONNX model file is checked against a recorded SHA256 checksum. The model and tokenizer are cached in memory when first needed; subsequent requests reuse the loaded session. Inference runs locally on CPU without an API key or external inference request. Network access is still needed to download the model and dependencies when building the image.

Example from a successful live inference test:

```json
{
  "status": "success",
  "model": "distilbert/distilbert-base-uncased-finetuned-sst-2-english",
  "sentiment": "POSITIVE",
  "confidence": 0.9999
}
```

The confidence is the model's predicted class probability for that input, not measured classification accuracy. No model training or comprehensive accuracy benchmark was performed. The `/health` endpoint measures application liveness, not model readiness; separate inference tests validate model functionality.

## DevSecOps and deployment controls

### Continuous integration

GitHub Actions runs on pushes to `main` and `project/**`, pull requests targeting `main`, and manual workflow dispatch. The job uses Python 3.11 and performs the following checks in order (excluding setup steps):

| Check | Enforcement |
|---|---|
| Gitleaks | Scans Git history for potential exposed secrets, with redacted output |
| Ruff | Checks application, tests and deployment verifier source |
| Pytest | Exercises health, invalid inputs, mocked classification and inference failure |
| Hadolint | Checks the project Dockerfile |
| Docker build | Builds the application image, including the checked model file |
| Trivy | Fails on HIGH or CRITICAL OS/library findings with available fixes |
| Offline inference | Runs positive and negative model assertions with container networking disabled; verifies non-root UID |

The local `make check` target performs Ruff and Pytest. The remaining build, security and offline inference checks run through GitHub Actions. A passing Trivy scan represents compliance with the configured severity and fix-availability policy, not the absence of all vulnerabilities.

### Deployment approval and rollback

`verify_ci.py` queries the public repository's GitHub Actions API for the requested full commit SHA. It requires a completed, successful push-triggered CI run, a successful `security-and-build` job and successful conclusions for all seven required steps. Missing, incomplete, failed or unavailable verification blocks deployment.

`deploy.sh` invokes the verifier, uses CMX to find the active `secure-ai-devops` instance and validate its floating IPv4 address, and uses strict SSH host verification. It transfers application files from `git archive` for the approved commit, builds a commit-tagged image remotely and performs offline inference checks before replacing the running container. The old container is retained temporarily while the new instance is checked using `/health` and a live positive inference request. Rollback logic attempts to restore the prior container on deployment failure; the intentional rollback failure path has not been tested.

The demonstrated deployment rebuilds approved source on Jetstream2 rather than promoting the exact CI-scanned image artifact. Deployment approval is therefore a source-revision gate, not image provenance verification. Cloud credentials and SSH private keys remain outside GitHub.

### Runtime controls

- The Dockerfile runs the service as `appuser` (UID 10001), not root.
- The deployment and Compose configurations drop all Linux capabilities and enable `no-new-privileges:true`.
- Port 8000 is published on `127.0.0.1` only.
- Docker runs recurring HTTP liveness checks and uses the `unless-stopped` restart policy.
- Model integrity and dependency consistency are checked at build time. The image uses pinned direct dependencies, but not a fully locked transitive dependency tree or a digest-pinned base image.
- Nginx restricts external access to the health endpoint; it does not expose inference or interactive API documentation.

## Observability and incident reporting

Docker liveness checks monitor the application internally. UptimeRobot checks the restricted Nginx endpoint externally at five-minute intervals. The configured monitor used a European region during testing; the application itself remains on Jetstream2 in the United States.

Two separate Discord webhooks provide alerts in the project channel:

| Source | Alert content |
|---|---|
| GitHub Actions | Failed stage, general stage-specific explanation, repository, branch, commit, deployment approval status and workflow link |
| UptimeRobot | External downtime, HTTP error information and recovery |

The CI notification step runs on failure for non-pull-request events; PR-triggered runs do not send the webhook notification. The webhook URL is provided by the GitHub Actions secret `DISCORD_WEBHOOK_URL`. No raw CI logs or webhook credentials are published. UptimeRobot holds its own webhook configuration.

Nginx was configured to allow GET and HEAD on `/health` and forward either to FastAPI as GET. Unauthorized monitoring requests return 403; other paths return 404. An unavailable application returns 502 through the proxy. This permits an external monitor to detect a real outage without granting access to the AI endpoint.

During intentional VM shelving, pause the UptimeRobot monitor to avoid false downtime alerts; resume it after the instance and application are healthy.

## Reproduction guide

The following commands assume access to the course repository and an authorized Jetstream2 allocation. They are based on the implemented files and tested workflow. The monitoring bootstrap script has passed shell syntax validation, but has not been exercised on a fresh VM. Do not run it on a shared Nginx host because it replaces the default site configuration.

### Local application validation

Clone the repository if it is not already present. For local testing, create a separate Python environment; do not install the application dependencies into the Cloudmesh environment. Python 3.11 matches the CI runtime.

```bash
git clone https://github.com/cloudmesh-ai-luc/vrideauxx.git
cd vrideauxx
python -m venv .venv
# Linux / WSL:
source .venv/bin/activate
# Windows Git Bash: use source .venv/Scripts/activate instead
python -m pip install -r project/requirements.txt -r project/requirements-dev.txt
make check
```

The tests mock the classifier, so the model files are not required for this local test step. A Docker-capable Linux host can build and execute the service using Compose:

```bash
docker compose -f project/docker-compose.yml up --build -d
curl -fsS http://127.0.0.1:8000/health
curl -fsS -X POST 'http://127.0.0.1:8000/analyze?text=I%20love%20this%20project'
docker compose -f project/docker-compose.yml down
```

Run the Compose commands only on a separate development host with no existing `secure-ai-devops` container or conflicting port. The demonstrated cloud Compose validation used a separate container and port with the previously built image to avoid disturbing the live service; the clean Compose build sequence above is a reproduction procedure, not a separate recorded test.

### Cloud provisioning and deployment

Use a separate Cloudmesh environment with CMX installed, Jetstream2 authentication configured outside Git, and an authorized SSH key pair. The VM must have Docker, Python 3, curl and sudo access. The deployment script assumes the instance name `secure-ai-devops` and an Ubuntu login user.

```bash
# In the Cloudmesh environment:
cmx vm --cloud jetstream list
# Only if the instance does not exist:
cmx vm --cloud jetstream start secure-ai-devops --ip yes
cmx vm --cloud jetstream info secure-ai-devops
```

Use an active VM with the correct floating IP. If shelved, unshelve the existing instance rather than creating a duplicate. Verify the SSH host fingerprint using a trusted console or other trusted channel before trusting a new host. Do not disable strict SSH host checking. Initial provisioning on Jetstream2 succeeded, although CMX's automated SSH readiness wait required manual verification.

From the project repository root, with the Cloudmesh environment active, run:

```bash
# Select the CI-approved commit to release.
SHA=$(git rev-parse HEAD)
python project/verify_ci.py "$SHA"
# Set SSH_KEY to the path of the authorized private key if needed.
# export SSH_KEY="$HOME/.ssh/your-jetstream-key.pem"
bash project/deploy.sh "$SHA" --check-only
bash project/deploy.sh "$SHA"
```

Wait for the corresponding push-triggered CI run to finish successfully before executing deployment. The preflight checks CI and CMX discovery without replacing the container. The full deployment does not automatically provision the VM or configure external monitoring.

For private API access, substitute the verified VM address and SSH key path in the following command. Keep the SSH tunnel open while using the API on the workstation.

```bash
ssh -i "$HOME/.ssh/your-jetstream-key.pem" \
    -N -L 8000:127.0.0.1:8000 ubuntu@VM_FLOATING_IP
```

In a second terminal or browser, access `http://127.0.0.1:8000/health` or `http://127.0.0.1:8000/docs`. Choose an unused local port if port 8000 is occupied.

### External monitoring setup

1. Create two Discord webhooks in a private project channel, one for CI and one for UptimeRobot. Store the CI webhook in the repository's `DISCORD_WEBHOOK_URL` Actions secret through authorized settings. Never commit webhook URLs.
2. With the application running, copy the version-controlled monitoring directory to the dedicated Ubuntu VM. For example, from the repository root using the verified IP and key:

    ```bash
    scp -r -i "$HOME/.ssh/your-jetstream-key.pem" \
        project/monitoring ubuntu@VM_FLOATING_IP:~/monitoring
    ```

3. On the VM, execute `bash ~/monitoring/setup.sh`. The script downloads the official IPv4 list, validates the addresses, generates the allowlist, installs the Nginx configuration, validates syntax and verifies local health. Refresh the list if UptimeRobot changes its addresses.
4. In Jetstream2, create and attach a dedicated security group allowing ingress TCP 80 for IPv4 (`0.0.0.0/0`); preserve existing SSH permissions. Nginx enforces the monitor allowlist. Do not open port 8000.
5. Configure an HTTP monitor in UptimeRobot for `http://VM_FLOATING_IP/health`, using the five-minute interval, and attach the separate Discord integration for Up and Down events.
6. Verify that the monitor is Up, that an external unlisted client receives 403 for `/health`, and that `/analyze` and `/docs` return 404 externally. On the VM, `curl -I http://127.0.0.1/health` should return 200.

For a controlled demonstration, after the monitor reports Up, temporarily stop the application container and confirm 502 responses and a Discord downtime alert. Arrange an automatic recovery before the test, and restart promptly once the alert arrives. Verify 200 responses and recovery notification. Do not do this on a production system.

### Lifecycle and cleanup

```bash
# Before planned downtime: pause the UptimeRobot monitor in its dashboard.
cmx vm --cloud jetstream shelve secure-ai-devops
# When needed again:
cmx vm --cloud jetstream unshelve secure-ai-devops
cmx vm --cloud jetstream info secure-ai-devops
```

After unshelving, confirm the active state, current floating IP, Docker health and Nginx status before resuming monitoring. If the IP changed, update the monitor and verify the SSH host identity. After the final demonstration, preserve evidence and release cloud resources according to course guidance; delete the monitor or leave it paused when the VM is no longer in use.

## Challenges, resolutions and changes from the proposal

| Challenge or original assumption | Resolution and rationale |
|---|---|
| Chameleon provisioning | After correcting a VM existence-check issue, provisioning still failed with a scheduler error indicating no valid host. Jetstream2 was selected instead and successfully provisioned through CMX. Provider contributions are documented separately. |
| External AI API | Hosted inference encountered billing requirements. Self-hosted DistilBERT ONNX removed runtime API credentials and enabled offline inference using the available CPU VM. |
| Multiple cloud providers | The revised project requirement allowed CMX with one non-local provider; Jetstream2 satisfies that selected scope. |
| Initial Trivy failure | Three HIGH-severity findings were identified. The Debian `libzstd1` package was updated and unnecessary setuptools removed. Dependency consistency was checked, and the security gate passed without reducing severity enforcement. |
| UptimeRobot HTTP 405 | Logs showed HEAD requests reaching a GET-only FastAPI endpoint. Nginx now forwards allowed monitoring requests as GET while retaining the allowlist and other restrictions. |
| Automatic deployment on merge | A manually initiated but automatically CI-gated local release avoids placing cloud credentials in GitHub or maintaining a dedicated runner. |
| GitHub branch protection | Course repository administration was unavailable to the student. The deployment gate blocks unapproved releases but does not prevent merging a failed revision; repository-level restrictions require an authorized administrator. |

The monitoring objectives from the proposal, including UptimeRobot and Discord notifications, were retained and validated. Changes in hosting, AI inference and deployment initiation reflect the available course resources and the non-production scope.

## Limitations and future work

- This project is an educational demonstration and is not intended for production use. 
- Deployment is not fully unattended; it requires a locally authenticated CMX environment and a deliberate command.
- CI validates an image built from the approved revision; the remote build is not guaranteed to be the identical scanned artifact. Production promotion would use a scanned immutable image digest and provenance verification.
- Rollback logic is present but its failure path has not been intentionally tested. Container replacement can introduce a brief outage; this is not a zero-downtime release design.
- The monitoring setup script has not been tested on a fresh VM. The IPv4 allowlist requires maintenance, and monitoring is paused when compute resources are intentionally shelved.
- The public monitoring endpoint uses HTTP without TLS; only non-sensitive liveness information is exposed. The inference API is restricted to trusted local/SSH access and does not implement application-level authentication. Query text should not contain sensitive data; URL parameters may appear in access logs.
- Liveness monitoring does not continuously verify model readiness or classification quality. Production monitoring would add readiness checks, metrics, alert escalation and secure logging.
- Branch protection requires administrator permissions. CI failure alerts currently exclude PR-triggered runs, and stage-based explanations are not automated root-cause analysis of raw logs.
- This proof of concept does not provide production availability guarantees, exhaustive vulnerability coverage or comprehensive model-accuracy validation.

## Conclusion

The project demonstrates the integration of AI, cloud computing and DevSecOps using a working REST microservice rather than an isolated pipeline example. The application performed real CPU-based inference on Jetstream2, CI detected and rejected a vulnerable revision, remediation passed subsequent scans, and the deployment gate rejected both failed and incomplete CI runs. External monitoring and Discord notifications were verified through a real, controlled service interruption and recovery. Docker Compose and runtime restrictions were also validated.

The resulting implementation demonstrates security controls that have been exercised with both success and failure cases, while preserving the distinction between an academic proof of concept and a production-ready deployment system.

### LLM-assisted development

LLMs were used for implementation planning, coding assistance, troubleshooting, test design and documentation assistance. Generated changes were applied locally, with actual CI results, terminal output, cloud deployment checks and monitoring events used to evaluate and validate the implementation. The daily progress record provides additional details about this process.

### References

- [Cloudmesh AI VM](https://github.com/cloudmesh-ai/cloudmesh-ai-vm)
- [Jetstream2 documentation](https://docs.jetstream-cloud.org/)
- [FastAPI](https://fastapi.tiangolo.com/)
- [DistilBERT SST-2 model](https://huggingface.co/distilbert/distilbert-base-uncased-finetuned-sst-2-english) and [ONNX Runtime](https://onnxruntime.ai/)
- [GitHub Actions](https://docs.github.com/en/actions)
- [Docker](https://docs.docker.com/) and [Docker Compose](https://docs.docker.com/compose/)
- [Gitleaks](https://github.com/gitleaks/gitleaks), [Ruff](https://github.com/astral-sh/ruff), [Pytest](https://docs.pytest.org/), [Hadolint](https://github.com/hadolint/hadolint) and [Trivy](https://trivy.dev/)
- [Nginx reverse proxy](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)
- [UptimeRobot](https://uptimerobot.com/) and [official IPv4 monitoring list](https://cdn.uptimerobot.com/api/IPv4.txt)
- [Discord webhooks](https://support.discord.com/hc/en-us/articles/228383668-Intro-to-Webhooks)
- [MkDocs Material](https://squidfunk.github.io/mkdocs-material/)


## Appendix A — Validation Results and Supporting Evidence

### Application and deployment

| Test | Observed result |
|---|---|
| Local Ruff and Pytest on merged main | All checks passed; 8 passed in 0.44 s |
| Live positive and negative inference | Correct expected labels for the tested examples |
| Offline AI inference | Passed on CI and during cloud deployment |
| Model checksum and dependency consistency | Passed |
| Failed commit deployment preflight | Correctly blocked |
| Incomplete CI on main | Correctly blocked |
| Approved commit deployment preflight | Passed; CMX discovered the VM |
| Integrated cloud deployment | Successfully deployed commit `19cc6b5` |
| Runtime identity | UID 10001 (`appuser`) |
| Capability and privilege restrictions | ALL dropped; `no-new-privileges:true` |
| Docker Compose isolated test | Healthy in 5.8 s; inference and cleanup passed |
| Shelve / unshelve | Application resumed and retained its floating IP in the observed test |

The final merged implementation commit `f3d5eab` passed all required CI checks. The deployed service was last explicitly released from `19cc6b5`; the later monitoring configuration was applied and tested on the VM separately. No separate full redeployment of the merged commit is claimed.

### Monitoring and notification tests

| Scenario | Observed response / result |
|---|---|
| Local GET and HEAD `/health` after correction | HTTP 200 |
| Unlisted external `/health` | HTTP 403 |
| Local POST `/health` through Nginx | HTTP 403 |
| External `/analyze` and `/docs` through Nginx | HTTP 404 |
| Intentional Pytest failure on a temporary branch | Discord CI failure alert received |
| Initial external HEAD request | HTTP 405; Discord downtime alert received |
| HEAD compatibility correction | HTTP 200; Discord recovery alert received |
| Controlled application outage | HTTP 502; Discord downtime alert received |
| Container restart and health restoration | HTTP 200; Discord recovery alert received |

Selected monitoring log events (UTC, November 30; evening of November 29 local time):

| Time | Event |
|---|---|
| 01:09–01:10 | UptimeRobot HEAD requests returned 405 |
| 01:15 | UptimeRobot received HTTP 200 after proxy correction |
| 01:31–01:32 | External checks returned HTTP 502 during deliberate outage |
| 01:33 | Local health returned HTTP 200 after restart |
| 01:37 | UptimeRobot received HTTP 200, confirming external recovery |

Screenshots of Discord alerts, the monitoring dashboard and terminal results were collected during testing. The documentation update does not embed screenshots that have not yet been selected and reviewed for sensitive information.

### Repository evidence

| Evidence | Link |
|---|---|
| Original failed Trivy scan | [CI run 46211359849](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46211359849) |
| Successful security remediation | [CI run 46212554053](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46212554053) |
| Integrated deployment revision | [Commit 19cc6b5](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/19cc6b5bbd3b800aff6ed17dcd6bb9117ef4b8b1) · [CI run 46220224990](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46220224990) |
| Discord CI notification code | [Commit ac89afb](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/ac89afb) |
| Reproducible monitoring configuration | [Commit 5d28a53](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/5d28a53) |
| Linux script portability | [Commit 40095ee](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/40095ee) |
| Final pull request | [Merged PR #6](https://github.com/cloudmesh-ai-luc/vrideauxx/pull/6) · [PR CI run 46336876198](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46336876198) |
| Final implementation | [Commit f3d5eab](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/f3d5eab6612b6ce07da9afd0771dffa120753c1b) · [Main CI run 46337709971](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46337709971) |
| Detailed daily project record | [STATUS.md](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/assignments/STATUS.md) |

<!-- comp488-evidence:repository-links:start -->
**December 9, 2026 — continuous security validation**

A documentation-only commit triggered CI and detected eight HIGH-severity findings across three distinct vulnerabilities in Debian libc and OpenSSL packages. Patched dependency versions were pinned to satisfy Hadolint. The corrected Dockerfile subsequently passed all seven required CI stages, including Trivy and offline inference. This validates the rebuilt CI image; it does not claim another cloud deployment.

| Additional evidence | Repository link |
| --- | --- |
| Updated vulnerability findings | [DevSecOps CI run #42](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48401704048) |
| Successful remediation and full CI validation | [DevSecOps CI run #45](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308289) |
| Offline model inference: positive 0.9999, negative 0.9996 | [CI job logs](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308289/job/148690927562) |
| Intentional CI failure and Discord notification | [Notification test workflow](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46323396959) |
| Documentation publishing | [Successful publish-docs workflow](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308232) |
<!-- comp488-evidence:repository-links:end -->
