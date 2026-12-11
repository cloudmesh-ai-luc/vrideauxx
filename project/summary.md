# Secure AI‑Powered REST Microservice with Automated DevSecOps
**Author:** V. Rideaux
**Supervisor:** Gregor von Laszewski
**Keywords:** AI‑Powered REST Microservice, DevSecOps, FastAPI, DistilBERT, ONNX, Cloudmesh, Jetstream2

# Project Overview
The project demonstrates the integration of the three principal course areas – Cloud Computing, Artificial Intelligence and DevOps – by delivering a containerized FastAPI REST microservice for sentiment analysis.  The service uses a self‑hosted DistilBERT model exported to ONNX for offline inference, is packaged in a hardened non‑root Docker image, and is orchestrated via Docker Compose.  The implementation is fully automated, CI‑gated, and deployed to a Jetstream2 virtual machine.

# Cloud Computing
Cloud resources are provisioned programmatically with **Cloudmesh CMX** on **Jetstream2** (Ubuntu 24.04, ≈2 vCPU, 6 GiB RAM).  The VM runs the Docker containers behind an **Nginx** reverse‑proxy that restricts the inference endpoint to the local loopback interface while exposing only an IP‑allow‑listed health check.  The workflow includes VM discovery, SSH source transfer, remote image building, and VM shelving/unshelving, ensuring reproducible deployment without needing GPU instances.

# DevOps
The CI pipeline runs on **GitHub Actions** and enforces a multi‑stage validation gate before any cloud deployment is permitted.  Stages include secret scanning (Gitleaks), static analysis (Ruff), linting (Hadolint), unit testing (pytest), Docker image build, vulnerability scanning (Trivy) and offline AI inference validation.  Successful completion of all stages triggers a commit‑specific deployment script (`deploy.sh`/`verify_ci.py`) that SSHs into the Jetstream2 VM, swaps containers, performs health checks and notifies on Discord.  Docker Compose is used for local validation of the container stack.

# AI
The application embeds a **DistilBERT** transformer fine‑tuned on the SST‑2 sentiment dataset.  Model weights are fetched at image‑build time from a pinned repository revision and verified with a SHA‑256 checksum.  Inference runs locally on the VM’s CPU via **ONNX Runtime**, providing deterministic predictions (`POSITIVE`/`NEGATIVE` with confidence scores) without any external AI service or API keys.

# Cross‑Domain Integration
The solution tightly couples cloud provisioning, DevOps automation and AI inference: Cloudmesh provisions the Jetstream2 VM, the CI pipeline validates code, security and model artifacts, and the containerized microservice delivers AI‑driven predictions.  Monitoring is handled by **Nginx** health checks, **UptimeRobot** external availability monitoring, and **Discord** notifications for CI failures, outage alerts and recovery events, illustrating a cohesive end‑to‑end workflow across all three domains.

# References
- Repository URL: [https://github.com/cloudmesh-ai-luc/vrideauxx](https://github.com/cloudmesh-ai-luc/vrideauxx)  
- Report URL: [https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/final-report.md](https://github.com/cloudmesh-ai-luc/vrideauxx/blob/main/project/final-report.md)  
- Documentation/Manual URL: [https://cloudmesh-ai-luc.github.io/vrideauxx/](https://cloudmesh-ai-luc.github.io/vrideauxx/)