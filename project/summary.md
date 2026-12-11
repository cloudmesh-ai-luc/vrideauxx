## Info

Class: 488 <br/>
Firstname: V.<br/>
Lastname: Rideaux<br/>
LUC e-mail: vrideaux@luc.edu<br/>
chameloncloud id: vrideaux24@gmail.com<br/>
access id: vrideaux<br/>
github id: vrideauxx<br/>

# Project Summary: Secure AI-Powered REST Microservice with Automated DevSecOps

## Technical Overview
This project delivers a containerized REST microservice for sentiment classification backed by a fail-closed, security-focused DevSecOps pipeline. Built with FastAPI and packaged as a hardened non-root Docker container, the service exposes a restricted `/health` endpoint for external availability monitoring and an internal `/analyze` endpoint for text classification. Rather than relying on a simple merge-to-deploy workflow, the pipeline enforces a commit-specific deployment gate: a release script verifies that the exact Git commit SHA passed seven sequential validation stages in GitHub Actions—secret scanning, linting, unit testing, Dockerfile auditing, image building, vulnerability scanning, and network-isolated offline inference—before allowing deployment to the cloud.

## Role of Cloud Computing
Cloud infrastructure is provisioned and managed programmatically via Cloudmesh CMX on Jetstream2 using an Ubuntu 24.04 virtual machine (2 vCPUs, 6 GB RAM). The VM hosts the containerized microservice behind an Nginx reverse proxy that binds the inference API strictly to the local loopback interface while exposing only the IP-allowlisted health endpoint externally. Cloud resource lifecycle operations—including VM discovery, SSH source transfer, remote image building, and VM shelving/unshelving—were validated to ensure reproducible deployment and floating IP retention without requiring expensive GPU instances.

## Role of Artificial Intelligence
The application embeds a pretrained DistilBERT transformer fine-tuned on the SST-2 English sentiment dataset, executed locally on the VM's CPU via ONNX Runtime. Model weights are fetched from a pinned revision during the image build and verified against a SHA256 checksum. By running quantized/optimized ONNX inference inside the container without external AI APIs or keys, the system achieves deterministic, offline-capable predictions (`POSITIVE` or `NEGATIVE` with softmax confidence scores) and enables reproducible functional testing inside the CI pipeline.

## Role of DevOps
DevOps practices unify automated quality assurance, shift-left security, and controlled delivery across the lifecycle. Locally, `make check` runs Ruff and Pytest prior to commits; in GitHub Actions, Gitleaks, Hadolint, Trivy, and an offline container inference test gate every build, sending automated Discord alerts on failure. Deployment is decoupled from hosted CI via a locally executed script (`deploy.sh` and `verify_ci.py`) that blocks unapproved or vulnerable commits before SSHing into the VM, performs health checks after swapping containers, and pairs Docker liveness probes with external UptimeRobot outage and recovery alerting.

## Scientific and Engineering Merit
The primary merit of this work lies in demonstrating verifiable, shift-left supply-chain security for cloud-hosted AI services under realistic academic resource constraints. By integrating real offline model execution directly into CI alongside OS vulnerability gating (catching and remediating live `libzstd1`, `libc`, and OpenSSL exposures) and commit-level deployment authorization, the project establishes a reproducible blueprint for preventing unverified code and broken model artifacts from reaching cloud infrastructure—without incurring commercial CI runner fees or exposing cloud credentials in hosted pipelines.