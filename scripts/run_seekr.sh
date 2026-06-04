#!/bin/bash
#SBATCH --partition=gpu-a4000
#SBATCH -c 1
#SBATCH --gpus=1
#SBATCH --mem=16g
#SBATCH -t 96:00:00
#SBATCH --job-name=seekr_mmvt
#SBATCH --output=/home/enarambulo/enarambulo/S_SEEKR2/seekr_7JRN_lig3/logs/ligand3_wuxi_%A.out
#SBATCH --error=/home/enarambulo/enarambulo/S_SEEKR2/seekr_7JRN_lig3/logs/ligand3_wuxi_%A.err
#
# Single entry point for ligand1_zinc GPU work.
#
# sbatch invocation:
#   sbatch run_ligand1.sh
#   sbatch --export=ALL,SEEKR_CMD=hidr,SEEKR_GPU_ARG=0 run_ligand1.sh
#   sbatch --export=ALL,SEEKR_CMD=mmvt,SEEKR_MMVT_INSTR=any run_ligand1.sh
#   sbatch --export=ALL,SEEKR_CMD=status run_ligand1.sh
#
# Direct invocation (legacy CLI still works):
#   ./scripts/run_ligand1.sh hidr [cuda_id]
#   ./scripts/run_ligand1.sh mmvt [anchor|any]
#   ./scripts/run_ligand1.sh status

set -euo pipefail
set -x

# ============================================================
# CONDA — source hook instead of mamba init
# ============================================================
source /home/enarambulo/miniforge3/etc/profile.d/conda.sh
echo "Running on node: $(hostname)"
echo "CUDA_VISIBLE_DEVICES=$CUDA_VISIBLE_DEVICES"
nvidia-smi
conda activate seekr2

# ============================================================
# PATHS
# ============================================================
ROOT="/home/enarambulo/enarambulo/S_SEEKR2/seekr_7JRN_lig3"

# logs/ must exist before SLURM writes --output / --error files
mkdir -p "$ROOT/logs"

cd "$ROOT"
source "$ROOT/env.sh"
source "$ROOT/scripts/gpu_common.sh"

# ============================================================
# PYTHONPATH — expose seekr2 and seekrtools packages
# ============================================================
export PYTHONPATH="/home/enarambulo/software/seekr2/seekr2:${PYTHONPATH:-}"

# ============================================================
# PARAMETERS — positional args (direct) or env vars (SLURM)
# ============================================================
if [[ $# -ge 1 ]]; then
    CMD="$1"
    shift
    GPU_ARG="${1:-0}"
    MMVT_INSTR="${1:-any}"
else
    CMD="${SEEKR_CMD:-hidr}"
    GPU_ARG="${SEEKR_GPU_ARG:-0}"
    MMVT_INSTR="${SEEKR_MMVT_INSTR:-any}"
fi

NAME=ligand3_wuxi
MODEL="models/${NAME}/model.xml"
BOUND="build/${NAME}/bound.pdb"
LOG="logs/${NAME}_hidr.log"
N_LEGS=12   # anchors 0->1 ... 14->15

count_hidr() {
    find "models/${NAME}" -path '*/building/hidr_smd_at_*.pdb' 2>/dev/null | wc -l
}

cmd_status() {
    local n
    n=$(count_hidr)
    echo "=== ${NAME} status ==="
    echo "HIDR seeded PDBs: ${n} / ${N_LEGS} (need ${N_LEGS} before MMVT)"
    if [[ -f "$LOG" ]]; then
        echo "Last HIDR log lines:"
        tail -5 "$LOG"
    fi
    for i in $(seq 0 15); do
        local prod="models/${NAME}/anchor_${i}/prod"
        if [[ -d "$prod" ]] && ls "$prod"/mmvt*.out &>/dev/null; then
            echo "  anchor_${i}: prod output present"
        fi
    done
}

cmd_hidr() {
    local cuda="${1:-$GPU_ARG}"
    local n
    n=$(count_hidr)

    if [[ "$n" -ge "$N_LEGS" ]]; then
        echo "[hidr] Already complete (${n} PDBs). Skip to: sbatch --export=ALL,SEEKR_CMD=mmvt run_ligand1.sh"
        exit 0
    fi

    if [[ ! -f "$MODEL" ]]; then
        echo "missing $MODEL" >&2; exit 1
    fi

    if [[ "$n" -gt 0 ]]; then
        echo "[hidr] Resuming (${n}/${N_LEGS} legs done)"
    else
        echo "[hidr] Starting fresh (${n}/${N_LEGS})"
    fi

    cd /home/enarambulo/software/seekr2/seekrtools/seekrtools/
    echo "[hidr] $(date -Is) SMD seeding ${NAME} on CUDA ${cuda}" | tee -a "$ROOT/$LOG"
    "$SEEKR_PY" hidr/hidr.py any "$ROOT/$MODEL" \
        -M SMD -p "$ROOT/$BOUND" -c "$cuda" \
        2>&1 | tee -a "$ROOT/$LOG"
    echo "[hidr] $(date -Is) finished" | tee -a "$ROOT/$LOG"
}
# Add this to your script right before the mmvt command to debug
echo "CUDA_VISIBLE_DEVICES=$CUDA_VISIBLE_DEVICES"
nvidia-smi
cmd_mmvt() {
    local n
    n=$(count_hidr)

    if [[ "$n" -lt "$N_LEGS" ]]; then
        echo "[mmvt] HIDR incomplete (${n}/${N_LEGS}). Run hidr first." >&2
        exit 1
    fi

    cd /home/enarambulo/software/seekr2/seekr2/seekr2
    MODEL_ABS="$(readlink -f "$ROOT/$MODEL")"

    echo "[mmvt] $(date -Is) starting all anchors on GPU 0"
    "$SEEKR_PY" run.py any "$MODEL_ABS" -c 0
}

usage() {
    echo "Usage (sbatch):  sbatch --export=ALL,SEEKR_CMD={status|hidr|mmvt} run_ligand1.sh"
    echo "Usage (direct):  $0 {status|hidr [cuda]|mmvt [anchor|any]}"
    exit 1
}

case "$CMD" in
    status) cmd_status ;;
    hidr)   cmd_hidr   "$GPU_ARG" ;;
    mmvt)   cmd_mmvt   "$MMVT_INSTR" ;;
    *)      usage ;;
esac