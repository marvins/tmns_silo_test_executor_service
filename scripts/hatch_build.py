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
#    File:    hatch_build.py
#    Author:  Marvin Smith
#    Date:    11/26/2026
#
#    Purpose:  Inject Git and build-time metadata into built wheels

"""Hatchling build hook that injects generated build provenance into wheels."""

#  Python Standard Libraries
import os
import shutil
import subprocess
import tempfile
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

#  Third-Party Libraries
from hatchling.builders.hooks.plugin.interface import BuildHookInterface


class Custom_Build_Hook( BuildHookInterface ):
    """Generate ``_build_info.py`` and include it in the wheel package."""

    def initialize( self, version: str, build_data: dict[str, Any] ) -> None:
        """Create build metadata before Hatchling collects wheel files."""
        root = Path( self.root )
        package_dir = self._package_dir( root )
        generated_root_path = tempfile.mkdtemp( prefix = "tmns-build-info-" )
        self._generated_root = Path( generated_root_path )

        info_file = self._generated_root / package_dir.name / "_build_info.py"
        info_file.parent.mkdir( parents = True )
        info_file.write_text( self._build_info_source( root ) )

        key = "force_include_editable" if version == "editable" else "force_include"
        build_data.setdefault( key, {} )[str( info_file )] = (
            f"{package_dir.name}/_build_info.py"
        )

    def finalize(
        self,
        version: str,
        build_data: dict[str, Any],
        artifact_path: str,
    ) -> None:
        """Remove the temporary generated-source tree after the wheel build."""
        del version, build_data, artifact_path
        generated_root = getattr( self, "_generated_root", None )
        if generated_root is not None:
            shutil.rmtree( generated_root, ignore_errors = True )

    @staticmethod
    def _package_dir( root: Path ) -> Path:
        """Return the single import-package directory under ``src/``."""
        src_dir = root / "src"
        packages = [
            path for path in src_dir.iterdir()
            if path.is_dir() and ( path / "__init__.py" ).is_file()
        ]
        if len( packages ) != 1:
            raise RuntimeError(
                f"expected exactly one package under {src_dir}, found {len( packages )}"
            )
        return packages[0]

    def _build_info_source( self, root: Path ) -> str:
        """Render generated Python constants for the current build."""
        commit = self._git_or_env( root, "TMNS_GIT_COMMIT", "rev-parse", "HEAD" )
        branch = self._git_or_env(
            root, "TMNS_GIT_BRANCH", "rev-parse", "--abbrev-ref", "HEAD"
        )
        dirty = self._dirty_or_env( root )
        build_date = os.environ.get(
            "TMNS_BUILD_DATE",
            datetime.now( UTC ).replace( microsecond = 0 ).isoformat()
            .replace( "+00:00", "Z" ),
        )
        return (
            '"""Build provenance generated during wheel construction."""\n\n'
            f"__build_date__ = {build_date!r}\n"
            f"__git_branch__ = {branch!r}\n"
            f"__git_commit__ = {commit!r}\n"
            f"__git_dirty__ = {dirty!r}\n"
        )

    @staticmethod
    def _git_or_env( root: Path, env_name: str, *git_args: str ) -> str:
        """Read a build metadata value from the environment or Git."""
        value = os.environ.get( env_name )
        if value:
            return value
        try:
            result = subprocess.run(
                ["git", "-C", str( root ), *git_args],
                check = True, capture_output = True, text = True,
            )
        except (OSError, subprocess.CalledProcessError):
            return "unknown"
        return result.stdout.strip() or "unknown"

    @staticmethod
    def _dirty_or_env( root: Path ) -> bool | None:
        """Return dirty state from the environment or Git, or None if unknown."""
        value = os.environ.get( "TMNS_GIT_DIRTY" )
        if value is not None:
            normalized = value.lower()
            if normalized not in {"0", "1", "false", "no", "true", "yes"}:
                return None
            return normalized in {"1", "true", "yes"}
        try:
            result = subprocess.run(
                ["git", "-C", str( root ), "status", "--porcelain"],
                check = True, capture_output = True, text = True,
            )
        except (OSError, subprocess.CalledProcessError):
            return None
        return bool( result.stdout.strip() )
