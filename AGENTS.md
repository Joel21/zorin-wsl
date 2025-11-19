# Repository Guidelines

## Project Structure & Module Organization
Core instructions live in `README.md`, which documents every build phase for the Lockard LLC Zorin-based WSL distro. Helper tooling consists of `lockard-icon.sh` (Bash script using ImageMagick) and the generated `lockard-llc.ico`. During builds keep heavy assets (`lockard-llc.iso`, `filesystem.squashfs`, `rootfs/`) inside `~/lockard-llc`. Mirror deliverables to Windows paths documented in the guide: `C:\lockard-llc\dist` for tarballs/icons and `C:\lockard-llc\wsl` for imported VHDX and swap files.

## Build, Test, and Development Commands
- `bash lockard-icon.sh` — regenerates the branded `.ico`; requires `magick` or `convert` in PATH.
- `sudo unsquashfs -d rootfs filesystem.squashfs` — expands the Zorin root filesystem pulled from the ISO.
- `tar --numeric-owner --acls --xattrs -czf lockard-llc.tar.gz rootfs` — packages the sanitized rootfs for import or `.wsl` renaming.
- `wsl --import lockard-llc "C:\\lockard-llc\\wsl" "C:\\lockard-llc\\dist\\lockard-llc.tar.gz" --version 2` — installs the distro for validation.
- `wsl --shutdown` — applies `.wslconfig` edits before re-running tests.

## Coding Style & Naming Conventions
Shell scripts use Bash with `set -euo pipefail`, two-space tabs, quoted variables, and `$(...)` substitution. Name every artifact with the `lockard-llc` prefix (`lockard-llc.iso`, `.tar.gz`, `.wsl`, `.ico`) so README steps stay copy/paste-safe and Windows mirrors remain tidy. Prefer ASCII filenames and document any new script flags inline.

## Testing Guidelines
Follow the README’s Phase 6–7 smoke tests immediately after importing: run `cat /etc/os-release`, `systemctl status`, and `explorer.exe .` inside the distro. When modifying icons or manifests also capture a SHA256 via `Get-FileHash` and confirm `wsl --list --online` shows your manifest entry. Added automation should expose a dry-run option plus commands to verify tarball integrity.

## Commit & Pull Request Guidelines
Commits should be imperative and phase-scoped (e.g., `Add Phase 3 masking helpers`). Describe the reasoning, key commands run, and any Windows vs. WSL steps. PRs must include: concise summary, affected phases/scripts, manual test evidence (command transcripts or screenshots for WSL import/OOBE), linked issues, and risk notes for distro consumers. Document required environment variables or secrets explicitly.

## Security & Configuration Tips
Do not ship `/etc/resolv.conf`, SSH keys, or cached credentials inside `rootfs/`; WSL will regenerate networking files. Update `%UserProfile%\.wslconfig` via `/mnt/c/Users/<user>/.wslconfig` and run `wsl --shutdown` to apply. Exclude large artifacts (`*.tar.gz`, `*.wsl`, `*.vhdx`) from version control or shared archives unless explicitly needed for distribution.
