#!/usr/bin/env bash
#
############################# INTELLECTUAL PROPERTY RIGHTS #############################
##                                                                                    ##
##                           Copyright (c) 2026 Terminus LLC                          ##
##                                All Rights Reserved.                                ##
##                                                                                    ##
##          Use of this source code is governed by LICENSE in the repo root.          ##
##                                                                                    ##
############################# INTELLECTUAL PROPERTY RIGHTS #############################
#
#    File:    container_build.sh
#    Author:  Marvin Smith
#    Date:    12/13/2026
#
#    Purpose:  Build the runtime image and smoke-test it.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

main() {
    while (( $# )); do
        case "$1" in
            -h|--help) echo "Usage: $(basename "$0") [-h] — build + smoke-test the runtime image"; exit 0 ;;
            *) die "unknown argument: $1" ;;
        esac
    done
    script_banner "$APP_ID image"
    require_container_tool
    mkdir -p "$OUTPUT_DIR"
    step_image 2>&1 | tee "$OUTPUT_DIR/3-image.log"
    step_smoke 2>&1 | tee "$OUTPUT_DIR/4-smoke.log"
    log "done — $APP_IMAGE:$VERSION built and verified"
}

main "$@"
