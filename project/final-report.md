# Secure AI-Powered REST Microservice with Automated DevSecOps Pipeline

**COMP 488 — Cloud Computing, DevOps, and AI**  
**V. Rideaux | Loyola University Chicago | Fall 2026**

## Abstract

This project demonstrates a security-focused DevSecOps pipeline designed to keep unverified code from reaching cloud infrastructure. Its core contribution is a fail-closed continuous integration (CI) deployment gate that requires a specific Git commit to pass seven automated validation stages before release. To test this workflow on a realistic workload, I built a lightweight REST microservice that performs CPU-based sentiment analysis using DistilBERT and ONNX Runtime. Cloudmesh CMX manages the Jetstream2 virtual machine, while a locally triggered deployment script verifies CI approval before connecting to the server. Through controlled testing, I validated vulnerability detection, offline model inference, cloud deployment, and external outage recovery. Overall, the system serves as an academic proof of concept for secure software delivery rather than a production-ready, multi-user application.

## 1. Objectives and scope

The goal of this project is to show how cloud computing, artificial intelligence, and DevOps can work together across the software delivery lifecycle, using automated security and functional checks as strict prerequisites for deployment. Rather than focusing on sentiment analysis itself, the central engineering challenge is preventing unapproved code revisions from reaching cloud infrastructure through the release pipeline. A lightweight sentiment classifier provides a realistic AI workload while keeping application complexity and cloud resource requirements manageable.

The project scope covers automated CI validation, commit-specific deployment authorization, CMX-managed cloud infrastructure, container hardening, and external operational monitoring. It intentionally excludes custom model training, public multi-tenant hosting, and production-scale performance guarantees.

The final implementation was merged into the course repository's `main` branch through [Pull Request #6](https://github.com/cloudmesh-ai-luc/vrideauxx/pull/6). Detailed installation and reproduction instructions are available in the [MkDocs technical documentation](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md).

## 2. Architecture and development environment

I developed the microservice on Windows using VS Code, Git Bash, and isolated Python virtual environments to keep application dependencies separate from the Cloudmesh toolchain. For continuous integration, GitHub Actions runs automated checks on a Linux runner with Python 3.11. Once approved, the application deploys to an Ubuntu 24.04 virtual machine on Jetstream2 provisioned with two vCPUs and 6 GB of RAM, which comfortably handles CPU-only inference without requiring a GPU.

![Development, CI validation, and commit-gated deployment](https://raw.githubusercontent.com/cloudmesh-ai-luc/vrideauxx/main/docs/project/images/architecture-ci.svg)

*Figure 1. Development and deployment workflow: seven CI checks, failure notification, and commit-specific approval before cloud deployment.*

![Runtime and monitoring architecture](https://raw.githubusercontent.com/cloudmesh-ai-luc/vrideauxx/main/docs/project/images/architecture-runtime.svg)

*Figure 2. Jetstream2 runtime architecture, private inference access, restricted health monitoring, and Discord alerts.*

Rather than deploying automatically on every merge, releases are triggered manually from a local workstation. The deployment script locates the active VM through CMX, transfers the approved source code over SSH, builds a commit-tagged container image, verifies offline inference, and swaps in the new container. GitHub Actions also sends Discord alerts if a non-pull-request build fails. On the server side, the inference API is restricted to trusted local or SSH-tunneled connections, leaving only a locked-down health endpoint exposed for external monitoring.

## 3. Application and AI implementation

The microservice uses FastAPI to expose two endpoints: `GET /health` for basic liveness monitoring and `POST /analyze` for sentiment classification. Requests to `/analyze` must contain non-blank text between 1 and 2,000 characters; malformed inputs return HTTP 422, while internal inference errors return a generic HTTP 503 so stack traces never leak to clients.

Under the hood, the service runs a pretrained DistilBERT classifier fine-tuned on the SST-2 English sentiment dataset. The tokenizer truncates inputs at 512 tokens, and ONNX Runtime executes inference locally on the CPU. Both the model and tokenizer are downloaded from a pinned revision during the Docker build, with the ONNX weights verified against a SHA256 checksum. Because everything runs inside the container, runtime inference requires no external AI APIs or API keys. Note that the returned confidence value reflects the model's softmax class probability for a single input rather than an experimentally calibrated accuracy score.

### 3.1. Application request flow

![Application inference data flow](https://raw.githubusercontent.com/cloudmesh-ai-luc/vrideauxx/main/docs/project/images/architecture-inference.svg)

*Figure 3. REST request validation, model execution, and JSON response.*

When a client submits a phrase such as “I love this project” to `POST /analyze`, the request moves through four steps:

1. **Input validation:** FastAPI checks the query parameter and rejects missing, empty, whitespace-only, or oversized text.
2. **Tokenization:** The cached tokenizer converts the input into token IDs and an attention mask, capping the sequence at 512 tokens.
3. **CPU inference:** ONNX Runtime runs the DistilBERT model on the CPU, and a softmax layer converts the raw logits into class probabilities, selecting the highest-scoring label rounded to four decimal places.
4. **Response formatting:** FastAPI returns a JSON payload containing the request status, model identifier, predicted sentiment, and confidence score.

In documented validation tests, this positive example returned `POSITIVE` with a confidence of `0.9999`. Because the classifier is strictly binary, neutral or mixed statements are still forced into either `POSITIVE` or `NEGATIVE`. The service also remains completely stateless—it stores no user history and performs no incremental model training.

### 3.2. Multiple-user access and concurrent requests

Because the REST API maintains no user sessions or conversation history, each request is self-contained. FastAPI and Uvicorn can handle overlapping requests concurrently by dispatching synchronous inference calls to a background thread pool. The container runs a single Uvicorn worker that initializes and caches the model and tokenizer once at startup, avoiding expensive reloads on every request while balancing CPU threads for ONNX Runtime.

Multiple authorized users can query the service concurrently through private network access or individual SSH tunnels to the VM. By design, the container binds exclusively to the host loopback interface, and Nginx proxies only the restricted `/health` endpoint to the outside world—blocking public access to `/analyze` and `/docs`. Because the system lacks user accounts, rate limiting, and tenant isolation, SSH access should never be handed out to untrusted users just to share the API.

Although the architecture supports concurrent requests in principle, all parallel inferences share the VM's two vCPUs and 6 GB of memory, and I have not yet benchmarked multi-user latency or throughput. Current tests confirm functional accuracy across sequential positive and negative inputs rather than verified concurrent capacity. Supporting broader multi-user traffic would require adding an authenticated HTTPS API gateway, rate limiting, bounded inference queues, and formal load testing across 1, 2, 4, and 8 simultaneous clients to guide worker and VM sizing.

## 4. DevSecOps and security methodology

Before committing changes locally, running `make check` executes Ruff for linting and Pytest for eight fast unit tests. Once code is pushed, GitHub Actions enforces a stricter seven-stage pipeline in sequence:

| Stage | Purpose |
|---|---|
| Gitleaks | Scans Git history for accidental secrets with redacted log output |
| Ruff | Enforces Python code quality and static analysis rules |
| Pytest | Validates health checks, input edge cases, mocked inference, and error handling |
| Hadolint | Audits the Dockerfile for best-practice and security issues |
| Docker build | Builds the self-contained application and model image |
| Trivy | Blocks builds with `HIGH` or `CRITICAL` OS/library vulnerabilities that have available fixes |
| Offline AI inference | Verifies real positive and negative predictions with networking disabled and confirms non-root execution |

### 4.1. Functional inference as a CI requirement

The final CI stage runs real sentiment classification directly inside the built container with networking completely disabled, while also verifying that the container runs as a non-root user. This bridges a critical gap left by mocked unit tests: an image can build cleanly and pass vulnerability scans yet still fail at runtime due to missing model weights, incompatible dependencies, or hidden network calls. By testing actual offline predictions in CI, the pipeline catches broken model packaging before deployment—acting as a functional integration gate rather than an accuracy benchmark.

### 4.2. Fail-closed CI deployment gate

To deploy a release, an operator manually runs `project/deploy.sh`, which immediately invokes `project/verify_ci.py` before touching any cloud infrastructure. The verifier checks the exact Git commit SHA against its latest push-triggered GitHub Actions run, confirming that the workflow and all seven stages succeeded. If the run is missing, incomplete, or failed, the script aborts before CMX discovery or SSH connections even begin.

Once verified, the script discovers the active Jetstream2 VM via CMX, transfers the approved source code over SSH, builds the image remotely, runs an offline inference sanity check, and swaps in the updated container. Post-deployment health and live inference checks confirm the rollout, triggering an automatic rollback to the previous container if verification fails.

This fail-closed design shifts security left by blocking unverified revisions prior to release. Because the remote image is rebuilt from approved source rather than promoted via an immutable registry digest, the gate governs source-revision approval along the scripted deployment path rather than locking down manual cloud actions or repository merges.

### 4.3. Runtime security

At runtime, the container runs under a dedicated unprivileged user (`UID 10001`), drops all Linux capabilities, enables `no-new-privileges`, and binds exclusively to the VM's loopback interface. Deployment scripts enforce strict SSH host-key verification, and sensitive credentials—such as the Discord webhook URL—stay out of source control via GitHub Actions secrets. On the host, Nginx restricts external `/health` checks to an explicit IPv4 allowlist, returns HTTP 404 for all other routes, and exposes only non-sensitive liveness status.

## 5. Experimental validation and results

Validation combined isolated unit tests, containerized offline inference, end-to-end cloud deployment, and deliberate failure injection. Mocking inference in Pytest allowed rapid verification of API logic independent of model weights, while the built image and live VM validated real model execution. Full test metrics and supporting artifacts are compiled in Appendices A and B.

The Trivy vulnerability scanner proved its value early by catching three `HIGH`-severity findings and blocking a broken build. Updating the vulnerable Debian `libzstd1` package and stripping unnecessary `setuptools` files resolved the issues, allowing the image to pass subsequent scans without lowering our security thresholds. Of course, passing a scan demonstrates policy compliance at build time rather than permanent immunity from future vulnerabilities.

A second real-world test occurred on December 9, when a documentation-only commit triggered CI and uncovered eight new `HIGH`-severity vulnerabilities across Debian `libc` and OpenSSL packages. Pinning patched package versions resolved the findings, and the updated Dockerfile passed all seven stages in CI run #45. This confirmed that continuous scanning catches upstream OS exposure even when application code sits untouched—though I validated this patch inside CI rather than redeploying it to Jetstream2.

External monitoring revealed a subtle protocol mismatch: UptimeRobot initially received HTTP 405 errors because its probes sent `HEAD` requests to a `GET`-only endpoint. Configuring Nginx to translate allowed `HEAD` requests into `GET` calls resolved the issue while keeping IP restrictions intact. During a subsequent controlled outage test, UptimeRobot detected the resulting HTTP 502 error and fired a Discord downtime alert, followed by a recovery alert once the container restarted and returned HTTP 200. Pairing Docker's internal liveness checks with external UptimeRobot probes provided end-to-end visibility within the monitor's five-minute polling interval.

End-to-end cloud deployment was demonstrated on November 28, followed by monitoring and repository integration validation on November 29. While the final merged commit (`f3d5eab`) passed all seven CI stages, the last live cloud deployment used commit `19cc6b5`.

## 6. Challenges and design decisions

Early plans considered calling an external AI inference API, which would have introduced potential usage billing and runtime network dependencies. Switching to local ONNX Runtime inference eliminated external API keys and enabled self-contained offline testing on an inexpensive CPU VM. For eligible research users, Jetstream2 also offers a managed inference service at no extra service-unit cost, which I examine as a future option in Section 7.1. On the infrastructure side, Chameleon Cloud provisioning consistently hit scheduler errors even after resolving a VM existence-check bug, leading me to standardize on Jetstream2 as the active CMX provider (documented further in `STATUS.md`).

Triggering deployments manually from a local workstation was a deliberate architectural choice: it keeps cloud SSH credentials out of GitHub and avoids maintaining a dedicated deployment runner. Because course repository permissions prevented enabling branch protection rules, commit-level verification in the deployment script serves as the primary release control—preventing unapproved code from deploying even if it gets merged. These trade-offs fit an academic environment well, though a production system would warrant automated, credential-federated releases.

### 6.1. Shared-repository adoption, licensing, and cost

During project review, a natural question arose: could ten students adopt this exact DevSecOps toolchain in a shared course organization without triggering unexpected cloud or CI bills? Here, the focus is on scaling the *development and CI infrastructure* across students rather than scaling concurrent client traffic to a single deployed API (discussed in Section 3.2).

Because the project uses a public GitHub repository with standard `ubuntu-latest` runners, GitHub Actions compute is free under [GitHub's Actions billing policy](https://docs.github.com/en/billing/concepts/product-billing/github-actions). Ten students working in public repositories do not automatically incur per-student CI compute charges—though private repositories, larger runners, and artifact storage carry different billing rules attributed to the repository owner. Even on free tiers, teams still need to respect runner concurrency limits and cloud VM quotas.

| Tool | Purpose | Shared educational use and cost considerations |
|---|---|---|
| [GitHub Actions](https://docs.github.com/en/actions) | Automated CI orchestration | Standard hosted runners in public repositories are free; monitor usage, storage, concurrency, and organization policies. |
| [Gitleaks CLI](https://github.com/gitleaks/gitleaks) | Secret scanning | MIT-licensed standalone scanner. The final workflow runs `ghcr.io/gitleaks/gitleaks:v8.30.1` directly, without the separate Action wrapper. |
| [Ruff](https://docs.astral.sh/ruff/) | Python static analysis | Open-source CLI; can run locally and in CI. |
| [Pytest](https://docs.pytest.org/) | Application unit tests | Open-source testing framework; can run locally and in CI. |
| [Hadolint](https://github.com/hadolint/hadolint) | Dockerfile linting | Open-source tool; CI execution uses runner resources. |
| [Trivy](https://trivy.dev/) | Container vulnerability scanning | Open-source scanner; image and vulnerability database downloads consume compute, bandwidth, and potentially storage. |
| [Docker](https://docs.docker.com/) | Container build and runtime | Docker Desktop permits free educational use; commercial subscriptions, registry services, and hosting are separate considerations. |
| [Cloudmesh CMX](https://github.com/cloudmesh-ai/cloudmesh-ai-vm) and [Jetstream2](https://docs.jetstream-cloud.org/) | Cloud VM management and deployment | Cloud allocations, VM quotas, and compute consumption are separate from GitHub Actions billing. |
| [UptimeRobot](https://uptimerobot.com/) and [Discord](https://discord.com/developers/docs/resources/webhook) | External availability monitoring and notifications | Monitor limits, service plan terms, and notification rate limits should be reviewed for class-wide adoption. |
| [DistilBERT](https://huggingface.co/distilbert/distilbert-base-uncased-finetuned-sst-2-english) and [ONNX Runtime](https://onnxruntime.ai/) | Local AI inference | No external inference API fee per request in this implementation; model downloads and CPU/memory usage still consume resources. |

Gitleaks highlights why distinguishing between a tool's open-source license and its CI wrapper matters. While the official [Gitleaks Action](https://github.com/gitleaks/gitleaks-action) requires an organization license key (currently free for organizations), the underlying standalone Gitleaks CLI is MIT-licensed. By running the version-tagged CLI container directly against a read-only repository mount, the pipeline avoids extra license-key administration while preserving full secret scanning. Similarly, [Docker Desktop's licensing policy](https://docs.docker.com/subscription-billing/desktop-license/) permits free educational use while separating out large commercial organizations.

To put CI consumption in perspective, ten students each running two five-minute builds per day across a five-day week would use roughly 500 runner-minutes—well within free public-repository allowances, though a private organization would draw down its included monthly quota. Encouraging students to run `make check` locally before pushing catches formatting and unit-test errors early without burning CI minutes. Overall, based on service terms as of December 10, 2026, this stack is well suited for multi-student coursework under public-repository rules, provided instructors set clear repository permissions, isolate student deployment targets, and monitor shared cloud allocations.

### 6.2. CI/CD platform selection: academic and enterprise environments

While GitHub Actions can deploy directly to cloud servers when given network access and credentials, decoupling hosted CI from local deployment works better for an academic project: it minimizes infrastructure overhead and avoids storing long-lived SSH keys in cloud secrets.

In a large enterprise setting, GitHub Actions scales effectively when paired with protected branches, environment approval gates, short-lived OIDC federated credentials, self-hosted private runners, immutable image promotion, and centralized audit logging. Self-managed alternatives like [Jenkins](https://www.jenkins.io/) offer deep customization and native private-network integration, at the cost of ongoing server maintenance, patching, and plugin administration. Ultimately, platform choice should reflect an organization's security governance, network topology, and operational capacity rather than team size alone.

## 7. Limitations and future work

Moving this proof of concept toward production readiness would require several upgrades:

- **Supply-chain and release hardening:** Promoting exact scanned container images via immutable digests, enforcing repository branch protection, and adding cryptographic provenance attestations.
- **Application security and readiness:** Enabling end-to-end TLS, adding user authentication and rate limiting, expanding `/health` to verify model readiness, and supporting neutral or nuanced sentiment classes.
- **Validation and operational automation:** Running multi-user concurrency benchmarks (Section 3.2), testing the container rollback path against a deliberately broken release, validating the monitoring setup script on a clean VM, and automating UptimeRobot pause/resume hooks during VM shelving.

### 7.1. Instructor feedback: Jetstream2-hosted LLM inference

During the final presentation on December 10, 2026, the instructor suggested replacing the local DistilBERT classifier with a larger language model hosted on the [Jetstream2 Inference Service](https://docs.jetstream-cloud.org/inference-service/overview/). Because Jetstream2 provides OpenAI-compatible APIs to eligible educational users without charging service units—accessible directly from cloud networks or via an Open WebUI proxy ([API documentation](https://docs.jetstream-cloud.org/inference-service/api/))—our lightweight VM could offload heavy inference without hosting a large model locally.

An instruction-following LLM could handle richer tasks, such as detecting neutral or mixed sentiment, weighing context, and generating brief explanations. However, these capabilities would need empirical verification rather than assumed accuracy gains. DistilBERT is purpose-built for fast, deterministic binary sentiment analysis and enables reproducible offline testing. Evaluating a hosted LLM would require benchmarking labeled, ambiguous inputs for accuracy, consistency, and latency—while recognizing that LLM-generated confidence scores are not equivalent to calibrated softmax probabilities.

Integrating a hosted LLM would keep the existing REST contract and commit-gated deployment workflow intact while swapping the inference backend. CI would shift toward deterministic mocked API tests, schema validation, and authorized live integration checks, since network-disabled container tests cannot validate remote endpoints. Adopting a remote API would also introduce new operational considerations around network availability, request timeouts, data privacy, and prompt injection defense.

## 8. Conclusion

This project demonstrates a practical, security-first DevSecOps pipeline anchored by a fail-closed, commit-specific deployment gate. By pairing an ONNX-backed sentiment microservice with Cloudmesh CMX and Jetstream2, the workflow proves that automated security controls can govern cloud delivery without heavy enterprise infrastructure. Across testing, the pipeline caught and blocked real container vulnerabilities, rejected unapproved or incomplete commits, validated offline model execution, and verified automated outage recovery.

Beyond the technical implementation, decoupling CI validation from local deployment credentials offers a practical blueprint for small teams and academic courses—enabling rigorous shift-left security and reproducible delivery within free public-repository tiers while clearly defining the path toward production governance.

## LLM assistance

Large language models assisted with implementation planning, coding, troubleshooting, test design, and documentation drafting. Every generated suggestion was verified against real unit tests, CI pipeline runs, terminal logs, cloud deployments, and monitoring alerts, as recorded in the project status history.

## References and reproducibility evidence

- [Project source and README](https://github.com/cloudmesh-ai-luc/vrideauxx)
- [Published MkDocs project website](https://cloudmesh-ai-luc.github.io/vrideauxx/)
- [Detailed technical documentation and reproduction guide](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md)
- [Weekly progress and validation history](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/assignments/STATUS.md)
- [Merged project PR #6](https://github.com/cloudmesh-ai-luc/vrideauxx/pull/6)
- [Initial failed security scan](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46211359849)
- [Successful vulnerability remediation](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46212554053)
- [Integrated deployment CI](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46220224990)
- [Final implementation CI](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46337709971)
- [December 9 security findings, CI run #42](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48401704048)
- [December 9 successful remediation, CI run #45](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308289)
- [Intentional CI failure notification test](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46323396959)
- [Cloudmesh AI VM](https://github.com/cloudmesh-ai/cloudmesh-ai-vm) and [Jetstream2 documentation](https://docs.jetstream-cloud.org/)
- [DistilBERT SST-2 model](https://huggingface.co/distilbert/distilbert-base-uncased-finetuned-sst-2-english) and [ONNX Runtime](https://onnxruntime.ai/)
- [Jetstream2 Inference Service overview](https://docs.jetstream-cloud.org/inference-service/overview/) and [Inference Service API access](https://docs.jetstream-cloud.org/inference-service/api/) (consulted December 10, 2026; proposed future work)
- [GitHub Actions](https://docs.github.com/en/actions), [Gitleaks](https://github.com/gitleaks/gitleaks), and [Trivy](https://trivy.dev/)
- [Docker](https://docs.docker.com/), [FastAPI](https://fastapi.tiangolo.com/), and [Nginx](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)
- [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
- [Gitleaks Action licensing](https://github.com/gitleaks/gitleaks-action) and [Gitleaks CLI](https://github.com/gitleaks/gitleaks)
- [Docker Desktop licensing](https://docs.docker.com/subscription-billing/desktop-license/)
- [GitHub deployment environments](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments) and [Jenkins](https://www.jenkins.io/)
- [Ruff](https://docs.astral.sh/ruff/), [Pytest](https://docs.pytest.org/), and [Hadolint](https://github.com/hadolint/hadolint)

## Appendix A — Detailed validation results

| Validation | Observed result | Supporting evidence |
|---|---|---|
| Final local Ruff and Pytest run | All checks passed; 8 tests passed in 0.44 s | [Terminal screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/local-tests.png); [Recorded validation results](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#application-and-deployment) |
| Final implementation CI | All seven required stages passed | [Merged implementation CI](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46337709971) |
| Initial Trivy scan | Three HIGH severity findings; CI failed | [Failed CI run](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46211359849) |
| Remediated Trivy scan | Passed without reducing enforcement threshold | [Remediation CI run](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46212554053) |
| Offline inference | Positive and negative examples passed | [Offline inference job logs](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308289/job/148690927562) |
| Failed and incomplete CI approval | Deployment preflight blocked | [Recorded validation results](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#application-and-deployment) |
| Integrated cloud deployment | Commit `19cc6b5` successfully deployed | [Deployed source revision](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/19cc6b5bbd3b800aff6ed17dcd6bb9117ef4b8b1); [Recorded validation results](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#application-and-deployment) |
| Runtime restrictions | UID 10001; all capabilities dropped; no new privileges | [Recorded validation results](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#application-and-deployment) |
| Isolated Docker Compose validation | Healthy in 5.8 s; inference and cleanup passed | [Recorded validation results](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#application-and-deployment) |
| Unlisted external health request | HTTP 403 | [Recorded monitoring tests](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#monitoring-and-notification-tests) |
| External inference and documentation paths | HTTP 404 | [Recorded monitoring tests](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#monitoring-and-notification-tests) |
| Intentional CI test failure | Discord notification received | [Intentional failure workflow](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46323396959); [Discord alert](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/discord-ci-failure.png) |
| Controlled service interruption | HTTP 502; downtime alert received | [Outage screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/monitoring-outage-confirmed.png); [Recorded monitoring tests](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#monitoring-and-notification-tests) |
| Recovery after container restart | HTTP 200; recovery alert received | [Recovery screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/monitoring-restored.png); [Incident activity log](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/monitoring-activity-log.png.png) |
| VM shelving and unshelving | Application resumed; floating IP retained in observed test | [Recorded validation results](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md#application-and-deployment) |
| December 9 security revalidation | Eight HIGH findings across three vulnerabilities; patched image passed all seven stages in run #45 | [Failed scan #42](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48401704048); [Successful CI #45](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308289) |
| Concurrent-user capacity | Not measured; proposed future load testing | Not tested; proposed future work |

Links to recorded validation results identify documented observations where a standalone log or screenshot is not linked. The local screenshot shows a separate successful test run (1.80 s); the 0.44 s result is recorded in the technical documentation.

The recorded timings are observations from the indicated tests, not performance benchmarks. The final merged implementation and the later remediated CI image are distinct from the last explicitly deployed source revision.

## Appendix B — Visual evidence and supporting records

The published [MkDocs project documentation](https://cloudmesh-ai-luc.github.io/vrideauxx/) and [project Markdown](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/project.md) contain the complete architecture diagrams, reproduction steps, validation logs, and visual evidence. The table below highlights key records supporting this report:

| Evidence | Record |
|---|---|
| Local Ruff and Pytest validation | [Terminal screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/local-tests.png) |
| Initial failed security validation | [CI run](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46211359849) |
| Successful remediation | [CI run](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/46212554053) |
| Successful integrated pipeline | [CI screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/ci-success.png) |
| Real offline inference and December 9 remediation | [CI job logs](https://github.com/cloudmesh-ai-luc/vrideauxx/actions/runs/48412308289/job/148690927562) |
| Deployment approval and implementation | [Verifier](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/verify_ci.py) · [Deployment script](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/deploy.sh) · [Deployed source revision](https://github.com/cloudmesh-ai-luc/vrideauxx/commit/19cc6b5bbd3b800aff6ed17dcd6bb9117ef4b8b1) |
| Automated CI failure notification | [Discord screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/discord-ci-failure.png) |
| External outage detection and recovery | [Outage screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/monitoring-outage-confirmed.png) · [Recovery screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/monitoring-restored.png) |
| External monitoring incident activity | [Activity log screenshot](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/docs/project/images/monitoring-activity-log.png.png) |
| Repository integration | [Merged PR #6](https://github.com/cloudmesh-ai-luc/vrideauxx/pull/6) |