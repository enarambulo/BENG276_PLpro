# Shared GPU helpers — source from run_ligand1.sh (not executed alone).

# Return space-separated GPU indices (e.g. "0 1 2 3").
detect_gpu_ids() {
  if [[ -n "${CUDA_VISIBLE_DEVICES:-}" ]]; then
    echo "$CUDA_VISIBLE_DEVICES" | tr ',' ' '
    return
  fi
  if command -v nvidia-smi &>/dev/null; then
    nvidia-smi --query-gpu=index --format=csv,noheader 2>/dev/null | tr '\n' ' '
    return
  fi
  echo "0"
}

# Parse user arg: auto | all | 0 | 0,1,2 | 2
resolve_gpu_list() {
  local arg="${1:-auto}"
  local -a ids
  case "$arg" in
    auto|all|"")
      read -ra ids <<< "$(detect_gpu_ids)"
      ;;
    *)
      arg="${arg// /}"
      IFS=',' read -ra ids <<< "$arg"
      ;;
  esac
  if [[ ${#ids[@]} -eq 0 ]]; then
    ids=(0)
  fi
  echo "${ids[@]}"
}

gpu_list_csv() {
  local ids=("$@")
  local IFS=,
  echo "${ids[*]}"
}
