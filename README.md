# What is this?

[![Release](https://github.com/amentumcms/Container-ovftool/actions/workflows/collect.yml/badge.svg?branch=main)](https://github.com/amentumcms/Container-ovftool/actions/workflows/collect.yml)

This is a project that automatically collects artifacts to ease in air-gapped transfer from the internet.

It runs actions on Push or on Mondays at 00:00 and creates a release.

In this case, it collects the source code repositories and the associated container images via skopeo for:

- as container image

## Vulnerability management

Images are scanned with Trivy and Grype in CI (`scripts/vuln_gate.py` fails the build on fixable CRITICAL/HIGH findings).

- Go stdlib: `govc` is built from source on the latest patched Go (`GO_VER` in the `Dockerfile`).
- OS packages: the runtime image runs `microdnf update` and removes unused packages (python3 stack, `unbound-libs`, `expat`, and their dependents).
- Known open findings: `krb5-libs` CVE-2026-137717, CVE-2026-144713 and CVE-2026-144715 (High). They affect the Kerberos KDC/`kadmind` servers, which are not shipped; the library is required by `ovftool` and `libcurl-minimal`; Red Hat has no fix yet (upstream fixed in krb5 1.22.4). A rebuild picks up the fix once a patched package is available. They are unfixed, so the gate does not fail on them.
