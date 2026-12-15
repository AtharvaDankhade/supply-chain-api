# Zero-Trust Container Supply Chain API (`supply-chain-api`)

A hardened Python microservice demonstrating **2027 DevSecOps software supply chain security**: multi-stage Distroless containerization, automated secret & vulnerability gating, SBOM generation, and keyless OIDC cryptographic image signing via GitHub Actions and Sigstore Cosign.

---

## Architecture & Pipeline Flow

```text
Feature Branch / PR ──▶ [ Gitleaks (Full Git History) ] ──┐
                    └──▶ [ Python Unit Tests           ] ──┼──▶ [ Local Buildx (Distroless) ]
                                                           │
   ┌───────────────────────────────────────────────────────┘
   ▼
[ Trivy CRITICAL Gate (exit-code: 1) ] ──▶ [ Syft CycloneDX SBOM Artifact ]
   │
   └── (Only on merge/push to `main`) ──▶ [ Push to GHCR ] ──▶ [ Cosign Keyless Sign (@sha256) ]
```

---

## Security & Hardening Highlights

| Control | Implementation | Why It Matters |
| :--- | :--- | :--- |
| **Minimal Attack Surface** | Multi-stage build using `gcr.io/distroless/python3-debian13:nonroot` | Removes shells (`/bin/sh`, `bash`), `apt`, `curl`, and OS bloat |
| **Least-Privilege Runtime** | Non-root numeric `USER 65532` (`nonroot`), `0.0.0.0:8085`, `.dockerignore` | Prevents container root privilege escalation & image secret leaks |
| **Least-Privilege CI Tokens** | Top-level `permissions: {}`; job-scoped `contents: read`, `packages: write`, `id-token: write` | Minimizes blast radius if any pipeline step is compromised |
| **Secret Leak Prevention** | `gitleaks/gitleaks-action@v3` with `fetch-depth: 0` & `persist-credentials: false` | Scans full commit history before builds or artifact creation |
| **Pre-Push CVE Gate** | `aquasecurity/trivy-action@0.35.0` scanning local build (`load: true, push: false`) | Blocks vulnerable images (`CRITICAL`, fixable) before reaching GHCR |
| **Software Transparency** | `anchore/sbom-action@v0` producing `sbom.cdx.json` (CycloneDX) | Enables instant zero-day package auditing across deployments |
| **Keyless Provenance** | `sigstore/cosign-installer@v4.1.4` signing immutable `@sha256` digest via OIDC | Zero static signing keys; tamper-proof verification via Sigstore Rekor |

---

## Image Hardening & CVE Evolution (Measured)

During development, automated Trivy scanning caught stale base-image vulnerabilities that manual inspection would miss:

| Stage | Base Image | Image Size (Disk / Content) | Trivy (`HIGH` / `CRITICAL`) | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **v1** | `python:3.12-slim` | `177 MB` / `43.3 MB` | `56 HIGH`, `0 CRITICAL` | Contains shell & package utilities |
| **v2** | `distroless/python3-debian12:nonroot` | `80.3 MB` / `19.7 MB` | `118 HIGH`, `2 CRITICAL` | Trivy caught stale Debian 12 CVEs |
| **v3** | `distroless/python3-debian13:nonroot` | `~80 MB` / `~19.7 MB` | `34 HIGH`, `0 CRITICAL` | Current hardened production runtime |

---

## Run & Verify Locally

### 1. Run Unit Tests
```bash
python3 -m unittest -v
```

### 2. Pull & Run the Container
```bash
docker run --rm -p 8085:8085 ghcr.io/atharvadankhade/supply-chain-api:latest
curl -i http://localhost:8085/health
```
Expected response:
```json
{"status": "healthy", "version": "1.0.0"}
```

### 3. Verify Cryptographic Signature Before Running (Zero-Trust Check)
Pin verification strictly to this repository's `main` workflow identity and GitHub Actions OIDC issuer using the immutable `@sha256` digest from the latest workflow run:

```bash
cosign verify \
  --certificate-identity="https://github.com/AtharvaDankhade/supply-chain-api/.github/workflows/ci.yml@refs/heads/main" \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  ghcr.io/atharvadankhade/supply-chain-api@sha256:f94f14c8abeea0eb773b50274b902a337b19a8624f1b0f030e3d89ce0ed440ed
```

---

## Key Engineering Takeaways
* **Immutable Digests > Mutable Tags:** Signing `:latest` allows tag-swapping attacks; signing `@sha256:...` binds cryptographic trust to exact image bytes.
* **Shift-Left Gating:** Scanning with Trivy on locally loaded Buildx images (`push: false`) prevents unverified builds from ever entering the container registry.
* **Container Networking:** Binding to `0.0.0.0` (rather than `127.0.0.1` inside the container's isolated network namespace) is mandatory for host port-forwarding and orchestrator health probes.
