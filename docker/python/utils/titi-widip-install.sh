#!/bin/sh

set -x

# Install build dependencies
# We need build-base for cc.
# We might need flex libraries (-lfl) even if we don't run lex.
apk update && apk add build-base flex-dev

# Install the package
pip3 install --prefix="/build/python" $SOURCE

# Find where site-packages are
SITE_PACKAGES=$(find /build/python -name site-packages | head -n 1)

# Set PYTHONPATH so we can import the installed module
export PYTHONPATH=$SITE_PACKAGES

# Run the parser build script
python3 <<EOF
import sys
import os
import glob
import shutil

# Add site-packages to path
sys.path.append("$SITE_PACKAGES")

# Try to find the parser_bridge module
possible_paths = [
    os.path.join("$SITE_PACKAGES", "titi", "computer", "parser_bridge.py"),
    os.path.join("$SITE_PACKAGES", "lib", "computer", "parser_bridge.py"),
    os.path.join("$SITE_PACKAGES", "computer", "parser_bridge.py")
]

bridge_file = None
for p in possible_paths:
    if os.path.exists(p):
        bridge_file = p
        break

if not bridge_file:
    print("Could not find parser_bridge.py")
    sys.exit(1)

print(f"Found parser_bridge at {bridge_file}")

def build_parser_from_c(lib_dir):
    print(f"Building parser from C sources in {lib_dir}")
    lex_c = os.path.join(lib_dir, "lex.yy.c")
    yacc_c = os.path.join(lib_dir, "y.tab.c")

    if not os.path.exists(lex_c) or not os.path.exists(yacc_c):
        print(f"Missing pre-generated C files: {lex_c} or {yacc_c}")
        return False

    import subprocess
    try:
        # Compile directly from C files, skipping lex/yacc steps
        subprocess.run(["cc", "lex.yy.c", "y.tab.c", "-lfl", "-o", "_yaml_parser"], cwd=lib_dir, check=True)
        return True
    except Exception as e:
        print(f"Build failed: {e}")
        return False

# Find where the source files are. We look for lex.yy.c now.
c_files = glob.glob(os.path.join("$SITE_PACKAGES", "**", "lex.yy.c"), recursive=True)
if not c_files:
    print("Could not find lex.yy.c")
    # Fallback to finding yaml.l if C files missing?
    # But user said 'use published', implying C files should be there.
    sys.exit(1)

parser_src_dir = os.path.dirname(c_files[0])
print(f"Found parser C source in {parser_src_dir}")

if build_parser_from_c(parser_src_dir):
    print("Parser built successfully from C sources")

    # Ensure the binary is where parser_bridge expects it
    bridge_dir = os.path.dirname(bridge_file)
    if bridge_dir != parser_src_dir:
        src = os.path.join(parser_src_dir, "_yaml_parser")
        dst = os.path.join(bridge_dir, "_yaml_parser")
        print(f"Copying parser from {src} to {dst}")
        shutil.copy2(src, dst)

else:
    sys.exit(1)
EOF
