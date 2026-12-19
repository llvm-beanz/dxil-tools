#!/usr/bin/env python3
#
# This file is distributed under the University of Illinois Open Source
# License. See LICENSE.TXT for details.

"""Detect SPIR-V or DXIL input and run the corresponding shader analyzer."""

import argparse
import os
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", nargs="?", default="-", help="input shader (default: stdin)")
    parser.add_argument("-o", default="-", metavar="filename", help="output JSON (default: stdout)")
    args = parser.parse_args()

    try:
        data = None
        if args.input == "-":
            data = sys.stdin.buffer.read()
            magic = data[:4]
            filename = "-"
        else:
            filename = os.path.abspath(args.input)
            with open(filename, "rb") as f:
                magic = f.read(4)

        if magic in (b"\x03\x02\x23\x07", b"\x07\x23\x02\x03"):
            script = Path(__file__).resolve().with_name("spirv-analyze.py")
            command = [sys.executable, str(script)]
        elif magic in (b"BC\xc0\xde", b"\xde\xc0\x17\x0b", b"DXBC"):
            command = ["dxil-analyze"]
        else:
            raise ValueError(
                f"{args.input}: unrecognized shader format "
                "(expected SPIR-V, DXIL bitcode, or DXContainer)"
            )

        command.extend([filename, "-o=" + args.o])
        if data is None:
            result = subprocess.run(command, stdin=subprocess.DEVNULL)
        else:
            result = subprocess.run(command, input=data)
        return result.returncode if result.returncode >= 0 else 128 - result.returncode
    except (OSError, ValueError) as error:
        parser.exit(1, f"{parser.prog}: error: {error}\n")


if __name__ == "__main__":
    sys.exit(main())
