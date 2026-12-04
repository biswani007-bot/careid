"""CLI entry point for the Redmi 8A (efe59a450606) Physical Device ADB Harness.

Zero external dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Optional, Sequence

_THIS_DIR = str(Path(__file__).resolve().parent)
if _THIS_DIR not in sys.path:
    sys.path.insert(0, _THIS_DIR)

from device_scenarios import (  # noqa: E402
    HarnessConfig,
    build_scenarios,
    execute_scenarios,
    filter_scenarios,
    generate_dry_run_plan,
)
from ui_locator import BASE_HEIGHT, BASE_WIDTH  # noqa: E402


DEFAULT_SERIAL = "efe59a450606"
DEFAULT_EVIDENCE_DIR = r"d:\careid\CAREID_doctor_app\audit_reports\HEALTH_RECORDS_017\evidence"
DEFAULT_DOCTOR_PHONE = "+16505550003"
DEFAULT_OTP = "123456"
DEFAULT_PATIENT_A = "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4"
DEFAULT_PATIENT_B = "fe398232-7c19-49af-adc0-ec26d71d8aec"


def parse_args(argv: Optional[Sequence[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="CAREID Doctor App Health Records 017 — Redmi 8A ADB E2E Harness",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate scenarios and 720x1520 coordinate scaling, emit plan JSON, and exit 0 without running ADB.",
    )
    parser.add_argument(
        "--tier",
        choices=["1", "2", "3", "4", "all"],
        default="all",
        help="Scenario tier to run (1, 2, 3, 4, or all).",
    )
    parser.add_argument(
        "--serial",
        default=DEFAULT_SERIAL,
        help=f"Target ADB device serial (default: {DEFAULT_SERIAL}).",
    )
    parser.add_argument(
        "--evidence-dir",
        default=DEFAULT_EVIDENCE_DIR,
        help="Directory for screenshots, sanitized logs, and summary JSON.",
    )
    parser.add_argument(
        "--doctor-phone",
        default=DEFAULT_DOCTOR_PHONE,
        help="Authorized doctor phone number for OTP login.",
    )
    parser.add_argument(
        "--otp",
        default=DEFAULT_OTP,
        help="6-digit OTP code for login.",
    )
    parser.add_argument(
        "--patient-a",
        default=DEFAULT_PATIENT_A,
        help="Patient A identifier/name for scoping and switching scenarios.",
    )
    parser.add_argument(
        "--patient-b",
        default=DEFAULT_PATIENT_B,
        help="Patient B identifier/name for cross-patient isolation scenarios.",
    )
    parser.add_argument(
        "--skip-login",
        action="store_true",
        help="Reuse existing authenticated FlutterSharedPreferences session instead of UI OTP login.",
    )
    parser.add_argument(
        "--resolution",
        default=f"{BASE_WIDTH}x{BASE_HEIGHT}",
        help="Target WxH resolution for --dry-run coordinate scaling validation (default: 720x1520).",
    )
    parser.add_argument(
        "--plan-out",
        default=None,
        help="Optional explicit path for writing the --dry-run JSON plan.",
    )
    parser.add_argument(
        "--strict-ui-xml",
        action="store_true",
        help="Fail instead of marking steps unverified when UIAutomator XML is unavailable.",
    )
    return parser.parse_args(argv)


def _parse_resolution(res_str: str) -> tuple[int, int]:
    parts = res_str.lower().split("x")
    if len(parts) != 2:
        raise ValueError(f"Invalid resolution {res_str!r}; expected WxH (e.g. 720x1520)")
    w, h = int(parts[0]), int(parts[1])
    if w <= 0 or h <= 0:
        raise ValueError(f"Resolution must be positive: {res_str!r}")
    return w, h


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = parse_args(argv)
    config = HarnessConfig(
        serial=args.serial,
        evidence_dir=args.evidence_dir,
        doctor_phone=args.doctor_phone,
        otp=args.otp,
        patient_a=args.patient_a,
        patient_b=args.patient_b,
        skip_login=args.skip_login,
        tier=args.tier,
        strict_ui_xml=args.strict_ui_xml,
    )
    scenarios = filter_scenarios(build_scenarios(config), args.tier)

    if args.dry_run:
        actual_w, actual_h = _parse_resolution(args.resolution)
        plan = generate_dry_run_plan(
            scenarios,
            serial=config.serial,
            actual_w=actual_w,
            actual_h=actual_h,
            evidence_dir=config.evidence_dir,
            tier=config.tier,
        )
        plan_json = json.dumps(plan, indent=2)
        plan_file_label = "stdout_only"
        if args.plan_out:
            out_path = Path(args.plan_out)
            out_path.parent.mkdir(parents=True, exist_ok=True)
            out_path.write_text(plan_json, encoding="utf-8")
            plan_file_label = str(out_path)

        summary_line = (
            f"[DRY-RUN] serial={plan['serial']} tier={plan['tier']} "
            f"resolution={plan['target_resolution']} scenarios={plan['total_scenarios']} "
            f"steps={plan['total_steps']} tier_counts={json.dumps(plan['tier_counts'])} "
            f"plan_file={plan_file_label}"
        )
        print(summary_line)
        print(plan_json)
        return 0

    summary = execute_scenarios(scenarios, config)
    print(
        f"[LIVE] serial={summary['serial']} tier={summary['tier']} "
        f"passed={summary['passed']}/{summary['total']} "
        f"unverified={summary['unverified']} failed={summary['failed']}"
    )
    if summary["failed"] > 0:
        return 1
    if args.strict_ui_xml and summary["unverified"] > 0:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
