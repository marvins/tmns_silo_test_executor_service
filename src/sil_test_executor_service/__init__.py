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
#    File:    __init__.py
#    Author:  Marvin Smith
#    Date:    11/21/2026
#
#    Purpose:  Public API for sil_test_executor_service

"""sil_test_executor_service: SIL Test Executor Service (stub)."""

#  Python Standard Libraries
import tomllib
from importlib.metadata import PackageNotFoundError, version
from pathlib import Path

try:
    from ._build_info import (
        __build_date__,
        __git_branch__,
        __git_commit__,
        __git_dirty__,
    )
except ImportError:
    __build_date__ = "unknown"
    __git_branch__ = "unknown"
    __git_commit__ = "unknown"
    __git_dirty__ = None


def _project_version( distribution: str ) -> str:
    """Return the source pyproject version or installed distribution version."""
    pyproject = Path( __file__ ).resolve().parents[2] / "pyproject.toml"
    if pyproject.is_file():
        return tomllib.loads( pyproject.read_text() )["project"]["version"]
    try:
        return version( distribution )
    except PackageNotFoundError:
        return "0.0.0"


__version__ = _project_version( "sil-test-executor-service" )


def get_build_info() -> dict[str, str | bool | None]:
    """Return package version and generated build provenance."""
    return {
        "version": __version__,
        "build_date": __build_date__,
        "git_branch": __git_branch__,
        "git_commit": __git_commit__,
        "git_dirty": __git_dirty__,
    }


def version_details() -> str:
    """Return the formatted version/provenance string used by CLIs."""
    info = get_build_info()
    commit = str( info["git_commit"] )[:12]
    dirty = "-dirty" if info["git_dirty"] else ""
    return (
        f"{info['version']} "
        f"(git={commit}{dirty}, branch={info['git_branch']}, "
        f"built={info['build_date']})"
    )


__all__ = [
    "__build_date__",
    "__git_branch__",
    "__git_commit__",
    "__git_dirty__",
    "__version__",
    "get_build_info",
    "version_details",
]
