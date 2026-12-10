#!/usr/bin/env bash
# Generate AVB-disabled vbmeta image matching Motorola Razr 2024 (aito) rollback index 27.
# Disables AVB verification + Motorola KERN_PROT_META (GenieZone EL2 kernel protection).
# WARNING: Never re-lock the bootloader while a modified vbmeta is flashed!
set -euo pipefail

OUT="${1:-vbmeta_disabled_r27.img}"
ROLLBACK_INDEX="${ROLLBACK_INDEX:-27}"

if ! command -v avbtool >/dev/null 2>&1; then
  echo "ERROR: avbtool not found. Install android-tools / AOSP avbtool."
  exit 1
fi

avbtool make_vbmeta_image \
  --flags 3 \
  --rollback_index "$ROLLBACK_INDEX" \
  --padding_size 8192 \
  --output "$OUT"

echo "Built $OUT (flags=3, rollback_index=$ROLLBACK_INDEX, size=$(stat -c%s "$OUT") bytes)"
