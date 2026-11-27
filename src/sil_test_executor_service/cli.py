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
#    File:    cli.py
#    Author:  Marvin Smith
#    Date:    11/21/2026
#
#    Purpose:  Command-line entry point for sil-test-executor-service

"""Run the Test Executor Service without executing commands or scripts yet.

Normal execution blocks without opening network listeners. Help and version
requests exit immediately; SIGTERM and SIGINT request a clean service shutdown.
"""


#  Python Standard Libraries
import argparse
import signal
from threading import Event

#  Project Libraries
from . import __version__, version_details


def main( argv: list[str] | None = None ) -> int:
    parser = argparse.ArgumentParser(
        prog = "sil-test-executor-service",
        description = "SIL Test Executor Service — runs subsystem commands "
                      "and test-event scripts (stub)."
    )
    parser.add_argument(
        "--version", "-V",
        action = "version",
        version = f"%(prog)s {version_details()}"
    )
    # Keep address options compatible with future API configuration; no socket is bound.
    parser.add_argument( "--host", default = "0.0.0.0",
                         help = "reserved listen address; no listener is started" )
    parser.add_argument( "--port", type = int, default = 8080,
                         help = "reserved listen port; no listener is started" )
    args = parser.parse_args( argv )

    # Install handlers before announcing startup so supervisors can safely stop us.
    stopped = Event()

    def stop( signum: int, frame: object ) -> None:
        """Wake the idle service for graceful termination on SIGTERM or SIGINT."""
        stopped.set()

    previous = {sig: signal.signal( sig, stop ) for sig in (signal.SIGTERM, signal.SIGINT)}
    try:
        print( f"{parser.prog} {__version__} idle; no listeners "
               f"(reserved address {args.host}:{args.port})", flush = True )
        stopped.wait()
        print( f"{parser.prog} stopped", flush = True )
    finally:
        for sig, handler in previous.items():
            signal.signal( sig, handler )
    return 0
