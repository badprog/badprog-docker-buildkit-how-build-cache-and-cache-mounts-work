#!/usr/bin/env bash
# badprog.com
# -o errexit (-e)   -> the script stops when an error occurs.
# -o nounset (-u)   -> if a var isn't defined, triggers an error.
# -o pipefail       -> checks every pipe and if one fails, triggers an error.
set -euo pipefail


# ============================================================
# HELP
# ============================================================

usage() {
    cat <<EOF
Usage:
  $0 [STAGE] [BUST=NUMBER] [NO_CACHE=true|false]

Targets:
  apt-stage       Build APT stage
  ccache-stage    Build CCACHE stage
  pip-stage       Build PIP stage
  west-stage      Build WEST stage
  all             Build all stages independently

Options:
  BUST=NUMBER     Cache invalidation value (default: 1)
  NO_CACHE=true   Disable Docker layer cache (default: false)

Examples:
  $0 apt-stage
  $0 ccache-stage BUST=2
  $0 pip-stage BUST=3
  $0 west-stage BUST=2 NO_CACHE=true
  $0 all BUST=5
EOF
}


# ============================================================
# CONFIGURATION
# ============================================================

DOCKERFILE="Dockerfile"
IMAGE_REPOSITORY="badprog-cache"

DEFAULT_CACHE_BUST="1"
DEFAULT_NO_CACHE="false"


# ============================================================
# ARGUMENT VALIDATION
# ============================================================

if [[ $# -eq 0 || "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    usage
    exit 0
fi


# ============================================================
# ARGUMENTS
# ============================================================

TARGET="${1}"
shift

CACHE_BUST="${DEFAULT_CACHE_BUST}"
NO_CACHE="${DEFAULT_NO_CACHE}"

for arg in "$@"; do
    case "${arg}" in

        BUST=*)
            CACHE_BUST="${arg#BUST=}"
            ;;

        NO_CACHE=true)
            NO_CACHE="true"
            ;;

        NO_CACHE=false)
            NO_CACHE="false"
            ;;

        *)
            echo "ERROR: Unknown argument: ${arg}"
            usage
            exit 2
            ;;
    esac
done


# ============================================================
# VALIDATION
# ============================================================

if [[ ! "${CACHE_BUST}" =~ ^[0-9]+$ ]]; then
    echo "ERROR: BUST must be a positive integer."
    exit 2
fi

if [[ ! "${NO_CACHE}" =~ ^(true|false)$ ]]; then
    echo "ERROR: NO_CACHE must be true or false."
    exit 2
fi

case "${TARGET}" in
    apt-stage|ccache-stage|pip-stage|west-stage|all)
        ;;
    *)
        echo "ERROR: Unknown target: ${TARGET}"
        usage
        exit 2
        ;;
esac


# ============================================================
# BUILD CONFIGURATION
# ============================================================

STAGES=(
    apt-stage
    ccache-stage
    pip-stage
    west-stage
)

if [[ "${TARGET}" == "all" ]]; then
    TARGETS=("${STAGES[@]}")
else
    TARGETS=("${TARGET}")
fi

if [[ ! -f "${DOCKERFILE}" ]]; then
    echo "ERROR: Dockerfile not found: ${DOCKERFILE}"
    exit 1
fi

# ============================================================
# BUILD FUNCTION
# ============================================================

build_stage() {

    local stage="$1"
    local start end elapsed result
    local image="${IMAGE_REPOSITORY}:${stage}"

    local build_args=(
        --progress=plain
        --target "${stage}"
        -f "${DOCKERFILE}"
        -t "${image}"
    )

    # Stage-specific cache invalidation
    case "${stage}" in
        apt-stage)
            build_args+=(--build-arg "APT_BUST=${CACHE_BUST}")
            ;;

        ccache-stage)
            build_args+=(--build-arg "CCACHE_BUST=${CACHE_BUST}")
            ;;

        pip-stage)
            build_args+=(--build-arg "PIP_BUST=${CACHE_BUST}")
            ;;

        west-stage)
            build_args+=(--build-arg "WEST_BUST=${CACHE_BUST}")
            ;;

    esac

    if [[ "${NO_CACHE}" == "true" ]]; then
        build_args+=(--no-cache)
    fi

    echo
    echo "============================================================"
    echo "BUILD START : $(date '+%Y-%m-%d %H:%M:%S')"
    echo "TARGET      : ${stage}"
    echo "IMAGE       : ${image}"
    echo "CACHE_BUST  : ${CACHE_BUST}"
    echo "NO_CACHE    : ${NO_CACHE}"
    echo "============================================================"

    start=$(date +%s)

    if docker build "${build_args[@]}" .; then
        result=0
        echo "BUILD RESULT: SUCCESS"
    else
        result=$?
        echo "BUILD RESULT: FAILURE"
    fi

    end=$(date +%s)
    elapsed=$((end - start))

    echo "------------------------------------------------------------"
    printf "BUILD TIME  : %02d min %02d sec\n" \
        $((elapsed / 60)) $((elapsed % 60))
    echo "BUILD END   : $(date '+%Y-%m-%d %H:%M:%S')"
    echo "============================================================"

    return "${result}"
}


# ============================================================
# MAIN
# ============================================================

TOTAL_START=$(date +%s)
FAILED_STAGES=()

for stage in "${TARGETS[@]}"; do
    if ! build_stage "${stage}"; then
        FAILED_STAGES+=("${stage}")
        echo "WARNING: Stage ${stage} failed."
    fi
done

TOTAL_END=$(date +%s)
TOTAL_ELAPSED=$((TOTAL_END - TOTAL_START))


# ============================================================
# FINAL SUMMARY
# ============================================================

echo
echo "============================================================"
echo "FINAL BUILD SUMMARY"
echo "============================================================"
echo "TARGET       : ${TARGET}"
echo "CACHE_BUST   : ${CACHE_BUST}"
echo "NO_CACHE     : ${NO_CACHE}"

if [[ ${#FAILED_STAGES[@]} -eq 0 ]]; then
    echo "RESULT       : SUCCESS"
else
    echo "RESULT       : FAILURE"
    echo "FAILED STAGES: ${FAILED_STAGES[*]}"
fi

printf "TOTAL TIME   : %02d min %02d sec\n" \
    $((TOTAL_ELAPSED / 60)) $((TOTAL_ELAPSED % 60))

echo "============================================================"

if [[ ${#FAILED_STAGES[@]} -gt 0 ]]; then
    exit 1
fi

exit 0
