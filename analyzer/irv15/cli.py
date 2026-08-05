from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

from .archive import ArchiveSafetyError, EvidenceSource
from .model import analyze_to_directory, verify_source


SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="ir_analyze.py",
        description="Trusted offline verifier/analyzer for Linux IR evidence packages.",
    )
    sub = parser.add_subparsers(dest="command", required=True)
    verify = sub.add_parser("verify", help="safely verify archive/schema/manifest/invariants")
    verify.add_argument("evidence", type=Path)
    verify.add_argument("--receipt", type=Path)
    verify.add_argument("--json-output", type=Path)

    analyze = sub.add_parser("analyze", help="verify and rebuild a SQLite case model")
    analyze.add_argument("evidence", type=Path)
    analyze.add_argument("--output", type=Path, required=True)
    analyze.add_argument("--receipt", type=Path)
    analyze.add_argument("--analyze-invalid-as-untrusted", action="store_true")

    export = sub.add_parser("export-sample", help="explicitly export one content-addressed sample")
    export.add_argument("evidence", type=Path)
    export.add_argument("--sha256", required=True)
    export.add_argument("--output", type=Path, required=True)
    export.add_argument("--receipt", type=Path)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    try:
        if args.command == "verify":
            result = verify_source(args.evidence, args.receipt)
            rendered = json.dumps(result.as_dict(), ensure_ascii=False, indent=2)
            if args.json_output:
                args.json_output.write_text(rendered + "\n", encoding="utf-8")
            print(rendered)
            return 1 if result.has_errors else 0

        if args.command == "analyze":
            result = verify_source(args.evidence, args.receipt)
            if result.unsafe_for_analysis and not args.analyze_invalid_as_untrusted:
                print(json.dumps(result.as_dict(), ensure_ascii=False, indent=2))
                print("Refusing analysis of invalid evidence; use --analyze-invalid-as-untrusted for manual salvage.", file=sys.stderr)
                return 2
            analyze_to_directory(args.evidence, args.output, result)
            print(args.output)
            return 1 if result.has_errors else 0

        digest = args.sha256.lower()
        if not SHA256_RE.fullmatch(digest):
            raise ValueError("--sha256 must be exactly 64 hexadecimal characters")
        result = verify_source(args.evidence, args.receipt)
        if result.has_errors:
            print("Refusing sample export from invalid evidence.", file=sys.stderr)
            return 2
        relative = f"03_samples/sha256/{digest}.bin"
        with EvidenceSource(args.evidence) as source:
            if not source.exists(relative):
                raise FileNotFoundError(relative)
            args.output.mkdir(parents=True, exist_ok=True)
            destination = args.output / f"{digest}.bin"
            if destination.exists():
                raise FileExistsError(destination)
            actual = source.copy_member(relative, destination)
            if actual != digest:
                destination.unlink(missing_ok=True)
                raise ArchiveSafetyError("exported sample hash mismatch")
        print(destination)
        return 0
    except (ArchiveSafetyError, OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
