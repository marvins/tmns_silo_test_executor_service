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
#    File:    container_publish.sh
#    Author:  Marvin Smith
#    Date:    12/13/2026
#
#    Purpose:  Push the runtime image to the Nexus registry.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"

main() {
    while (( $# )); do
        case "$1" in
            -h|--help) echo "Usage: $(basename "$0") [-h] — push the runtime image to the registry"; exit 0 ;;
            *) die "unknown argument: $1" ;;
        esac
    done
    script_banner "$APP_ID image publish"
    require_container_tool
    mkdir -p "$OUTPUT_DIR"
    step_push_image 2>&1 | tee "$OUTPUT_DIR/5-push-image.log"
    log "done — $APP_IMAGE:$VERSION published"
}

main "$@"
