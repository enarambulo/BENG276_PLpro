#!/usr/bin/env bash
# One-time SEEKR2 + OpenMM environment for ligand1 farm handoff.
# Usage:  cd seekr_7JRN && ./scripts/setup_environment.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
source "$ROOT/env.sh"

if ! command -v mamba >/dev/null 2>&1 && ! command -v conda >/dev/null 2>&1; then
  echo "ERROR: need mamba or conda on PATH" >&2
  exit 1
fi
MAMBA="$(command -v mamba 2>/dev/null || command -v conda)"

if [[ -x "$SEEKR_PY" ]]; then
  echo "[setup] existing env at $SEEKR_PY — verifying imports ..."
  if "$SEEKR_PY" -c "import seekr2, seekrtools, openmm, mdtraj; import seekr2plugin"; then
    "$SEEKR_PY" -c "import openmm as mm; print('CUDA:', mm.Platform.getPlatformByName('CUDA'))"
    echo "[setup] OK — nothing to install."
    exit 0
  fi
  echo "[setup] env broken — reinstalling ..."
fi

echo "[setup] creating conda env seekr2 (OpenMM 8.1 + plugin) ..."
"$MAMBA" create -n seekr2 -c conda-forge seekr2_openmm_plugin git pip -y
"$MAMBA" install -n seekr2 -c conda-forge "openmm=8.1" -y

export SEEKR_PY="$CONDA/envs/seekr2/bin/python"
"$SEEKR_PY" -m pip install -e "$ROOT/software/seekr2" -e "$ROOT/software/seekrtools"
"$SEEKR_PY" -m pip install "setuptools<81"

echo "[setup] verification:"
"$SEEKR_PY" -c "
import seekr2, seekrtools, openmm, mdtraj, parmed
import seekr2plugin
print('seekr2 OK, openmm', openmm.__version__)
print('platforms:', [openmm.Platform.getPlatform(i).getName() for i in range(openmm.Platform.getNumPlatforms())])
print('CUDA:', openmm.Platform.getPlatformByName('CUDA'))
"

echo ""
echo "[setup] Done. Before every session:  cd $ROOT && source env.sh"
