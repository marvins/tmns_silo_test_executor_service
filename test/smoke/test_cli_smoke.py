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
#    File:    test_cli_smoke.py
#    Author:  Marvin Smith
#    Date:    11/22/2026
#
#    Purpose:  Smoke tests for the sil-test-executor-service CLI —
#              drives the installed console script, mirroring the
#              container smoke test (`-h` / `--version`).

"""Smoke tests: installed CLI answers -h and --version."""

import shutil
import subprocess

import pytest

CLI = "sil-test-executor-service"

pytestmark = pytest.mark.skipif(
    shutil.which( CLI ) is None,
    reason = f"{CLI} not on PATH — install the wheel first"
)


def run_cli( *args: str ) -> subprocess.CompletedProcess:
    return subprocess.run(
        [CLI, *args], capture_output = True, text = True, timeout = 30
    )


def test_version_flag() -> None:
    result = run_cli( "--version" )
    assert result.returncode == 0
    assert CLI in result.stdout


def test_help_flag() -> None:
    result = run_cli( "-h" )
    assert result.returncode == 0
    assert "usage:" in result.stdout


def test_module_entrypoint() -> None:
    result = subprocess.run(
        ["python", "-m", "sil_test_executor_service", "--version"],
        capture_output = True, text = True, timeout = 30
    )
    assert result.returncode == 0
    assert CLI in result.stdout
