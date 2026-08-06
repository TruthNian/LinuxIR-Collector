from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell semantics")
class IOCFileTests(unittest.TestCase):
    def test_ioc_file_is_preserved_loaded_counted_and_used_for_matching(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/policy.sh"}"
. "{ROOT / "collector/modules/finalize.sh"}"
. "{ROOT / "collector/modules/volatile.sh"}"
base="{temp}"
out="$base/out"
ioc_file="$base/iocs.txt"
mkdir -p "$out"
printf 'alpha.example\\r\\n\\r\\n198.51.100.23\\r\\nalpha.example\\r\\n' > "$ioc_file"
# main.sh is the final entrypoint in the generated script. Load only its
# definitions for this focused argument/IOC contract test.
sed -e '/^if \\[ "\\${{IR_INTERNAL_ACTION_WORKER:-0}}" = 1/,$d' \\
    "{ROOT / "collector/main.sh"}" > "$base/main_defs.sh"
. "$base/main_defs.sh"

IR_RELEASE_ID=linux-ir-test
IR_SCHEMA_VERSION=15.2
ir_reset_top_level_internal_state
ir_defaults
ir_parse_args \\
    --profile standard \\
    --asset-label test-host \\
    --case-id IOC-FILE-TEST \\
    --ioc process-marker \\
    --ioc-file "$ioc_file" \\
    "$out"
ir_validate_args
ir_load_policy
ir_initialize_package

[ "$IR_IOC_COUNT" -eq 4 ]
cmp "$ioc_file" "$IR_ROOT/04_operator_context/iocs_supplied.raw"
printf 'process-marker\\nalpha.example\\n198.51.100.23\\nalpha.example\\n' > "$base/expected.txt"
cmp "$base/expected.txt" "$IR_ROOT/04_operator_context/iocs.txt"
awk -F '\\t' '$1 == "ioc_count" && $2 == "4" {{found=1}} END {{exit !found}}' \\
    "$IR_ROOT/00_case/invocation.tsv"
printf 'connection to 198.51.100.23 observed\\n' > "$base/matching.raw"
printf 'no supplied marker here\\n' > "$base/nonmatching.raw"
ir_ioc_match_raw_files "$base/matching.raw"
if ir_ioc_match_raw_files "$base/nonmatching.raw"; then
    exit 1
fi
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=20,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
