# Adaptiv iOS

A native SwiftUI client for Adaptiv, a personal training dashboard. Built for one user, sideloaded with SideStore on a free Apple ID. See [architecture.md](architecture.md) for the approach and [TASKS.md](TASKS.md) for progress.

## Secret protection

This repo is public. After cloning, enable the gitleaks pre-commit hook:

```sh
git config core.hooksPath .githooks
```

The hook needs [gitleaks](https://github.com/gitleaks/gitleaks) (`winget install Gitleaks.Gitleaks` on Windows) and blocks the commit if gitleaks is missing. CI runs gitleaks on every push, and GitHub push protection is on.

## Status

Phase 0 (repository setup) is done. The first spikes are next.
