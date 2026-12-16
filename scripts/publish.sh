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
#    File:    publish.sh
#    Author:  Marvin Smith
#    Date:    12/13/2026
#
#    Purpose:  Push the built wheel to the Nexus PyPI repository.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

main() {
    while (( $# )); do
        case "$1" in
            -h|--help) echo "Usage: $(basename "$0") [-h] — push the wheel to Nexus PyPI"; exit 0 ;;
            *) die "unknown argument: $1" ;;
        esac
    done
    script_banner "$APP_ID wheel publish"
    require_container_tool
    mkdir -p "$OUTPUT_DIR"
    step_push_wheel 2>&1 | tee "$OUTPUT_DIR/2-push-wheel.log"
    log "done — $APP_ID $VERSION wheel published"
}

main "$@"
