#!/usr/bin/env bash
set -euo pipefail

# Valve Steam Frame (SteamOS Linux ARM64) launcher helper.
# Ensures Vulkan / OpenXR defaults are clean for standalone execution.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/biathlon-vr.arm64" --rendering-driver vulkan --rendering-method mobile --xr-mode on "$@"
