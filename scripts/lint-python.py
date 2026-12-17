# /// script
# requires-python = ">=3.12"
# dependencies = ["ruff==0.17.7"]
# ///
"""Looks for mistakes and layout in the Python scripts, with the settings in ruff.toml.

uv run --locked scripts/lint-python.py          the check
uv run --locked scripts/lint-python.py --fix    repairs what can be repaired
"""

import subprocess
import sys

fix = sys.argv[1:] == ["--fix"]
steps = (["check", "--fix"], ["format"]) if fix else (["check"], ["format", "--check"])
sys.exit(max(subprocess.call([sys.executable, "-m", "ruff", *step]) for step in steps))
