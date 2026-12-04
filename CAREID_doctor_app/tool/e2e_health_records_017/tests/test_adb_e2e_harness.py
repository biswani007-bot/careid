"""Offline unit tests for the Redmi 8A ADB E2E Harness (zero device dependency)."""

from __future__ import annotations

import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from typing import Optional, Sequence

_TOOL_DIR = str(Path(__file__).resolve().parents[1])
if _TOOL_DIR not in sys.path:
    sys.path.insert(0, _TOOL_DIR)

import adb_e2e_harness  # noqa: E402
from adb_client import (  # noqa: E402
    KEY_ACCESS_TOKEN,
    KEY_REFRESH_TOKEN,
    LOGCAT_FORBIDDEN_PATTERNS,
    PNG_MAGIC,
    AdbClient,
    AdbError,
    CommandResult,
    ReverseTunnelGuard,
    SharedPrefsBackupGuard,
    mutate_shared_prefs_xml,
    parse_wm_size,
    redact_sensitive_text,
    scan_logcat_text,
)
from device_scenarios import (  # noqa: E402
    DeviceScenario,
    DeviceStep,
    HarnessConfig,
    build_scenarios,
    execute_scenarios,
    filter_scenarios,
    generate_dry_run_plan,
)
from ui_locator import (  # noqa: E402
    COORDINATE_REGISTRY,
    MOCK_FORBIDDEN_STRINGS,
    HybridUiLocator,
    MockDataLeakError,
    assert_no_mock_strings,
    dump_ui,
    find_mock_strings,
    find_node_in_xml,
    parse_bounds,
    parse_uiautomator_xml,
    scale_coordinates,
)


SAMPLE_UIDUMP_XML = """<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node index="0" text="" resource-id="" class="android.widget.FrameLayout" content-desc="" bounds="[0,0][720,1520]">
    <node index="1" text="Patients" resource-id="" class="android.view.View" content-desc="" clickable="true" bounds="[140,1400][250,1490]" />
    <node index="2" text="" resource-id="" class="android.widget.Button" content-desc="View Health Records" clickable="true" bounds="[60,1380][660,1460]" />
    <node index="3" text="Clinical Notes" resource-id="" class="android.view.View" content-desc="" clickable="true" bounds="[380,350][540,410]" />
  </node>
</hierarchy>
"""

OFFLINE_UIDUMP_XML = """<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node index="0" text="" resource-id="" class="android.widget.FrameLayout" content-desc="" bounds="[0,0][720,1520]">
    <node index="1" text="Unable to connect to server" resource-id="" class="android.view.View" content-desc="" clickable="false" bounds="[80,600][640,680]" />
    <node index="2" text="Retry" resource-id="" class="android.widget.Button" content-desc="Retry" clickable="true" bounds="[260,860][460,940]" />
  </node>
</hierarchy>
"""

PATH_A_401_UIDUMP_XML = """<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node index="0" text="" resource-id="" class="android.widget.FrameLayout" content-desc="" bounds="[0,0][720,1520]">
    <node index="1" text="Session expired (401 Unauthorized)" resource-id="" class="android.view.View" content-desc="" clickable="false" bounds="[80,600][640,680]" />
    <node index="2" text="Retry" resource-id="" class="android.widget.Button" content-desc="Retry" clickable="true" bounds="[260,860][460,940]" />
  </node>
</hierarchy>
"""

PATH_B_401_UIDUMP_XML = """<?xml version='1.0' encoding='UTF-8' standalone='yes' ?>
<hierarchy rotation="0">
  <node index="0" text="" resource-id="" class="android.widget.FrameLayout" content-desc="" bounds="[0,0][720,1520]">
    <node index="1" text="Phone" resource-id="" class="android.widget.EditText" content-desc="" clickable="true" bounds="[80,700][640,780]" />
    <node index="2" text="Send OTP" resource-id="" class="android.widget.Button" content-desc="Send OTP" clickable="true" bounds="[180,860][540,940]" />
  </node>
</hierarchy>
"""

SAMPLE_SHARED_PREFS_XML = """<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <string name="flutter.careid_doctor_profile_id">doc-uuid-001</string>
    <string name="flutter.careid_doctor_access_token">eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJkb2MifQ.sig123456</string>
    <string name="flutter.careid_doctor_refresh_token">refresh.secret.token.999</string>
    <string name="flutter.careid_doctor_phone">+16505550003</string>
</map>
"""


class FakeAdbRunner:
    """Deterministic in-memory ADB subprocess mock recording all invoked commands."""

    def __init__(
        self,
        *,
        idle_error: bool = False,
        reverse_initially_missing: bool = False,
        uidump_override: Optional[str] = None,
        fail_write_prefs: bool = False,
        fail_force_stop: bool = False,
        fail_start_activity: bool = False,
    ) -> None:
        self.calls: list[tuple[tuple[str, ...], Optional[bytes]]] = []
        self.idle_error = idle_error
        self.reverse_active = not reverse_initially_missing
        self.uidump_override = uidump_override
        self.fail_write_prefs = fail_write_prefs
        self.fail_force_stop = fail_force_stop
        self.fail_start_activity = fail_start_activity
        self.prefs_xml_bytes = SAMPLE_SHARED_PREFS_XML.encode("utf-8")
        self.focused_window = "mCurrentFocus=Window{fa76684 u0 com.careid.doctor/com.careid.doctor.MainActivity}"
        self.logcat_stdout = "01-01 10:00:00.000 I/flutter: timeline loaded cleanly\n"
        self.screencap_bytes = PNG_MAGIC + (b"\x00" * 12000)
        self.screencap_observations: list[dict[str, object]] = []

    def _current_uidump_xml(self) -> str:
        if self.uidump_override is not None:
            return self.uidump_override
        if not self.reverse_active:
            return OFFLINE_UIDUMP_XML
        if b"expired.invalid.jwt" in self.prefs_xml_bytes:
            if b"invalid.refresh.token" in self.prefs_xml_bytes:
                return PATH_B_401_UIDUMP_XML
            return PATH_A_401_UIDUMP_XML
        return SAMPLE_UIDUMP_XML

    def __call__(
        self,
        cmd: Sequence[str],
        input_bytes: Optional[bytes] = None,
        timeout: float = 30.0,
    ) -> CommandResult:
        cmd_t = tuple(cmd)
        self.calls.append((cmd_t, input_bytes))
        joined = " ".join(cmd_t)

        if "get-state" in cmd_t:
            return CommandResult(cmd_t, 0, b"device\n")
        if "wm" in cmd_t and "size" in cmd_t:
            return CommandResult(cmd_t, 0, b"Physical size: 720x1520\n")
        if "pm" in cmd_t and "packages" in cmd_t:
            return CommandResult(cmd_t, 0, b"package:com.careid.doctor\n")
        if "reverse" in cmd_t and "--list" in cmd_t:
            out = b"UsbFfs tcp:3001 tcp:3001\n" if self.reverse_active else b""
            return CommandResult(cmd_t, 0, out)
        if "reverse" in cmd_t and "--remove" in cmd_t:
            self.reverse_active = False
            return CommandResult(cmd_t, 0, b"")
        if "reverse" in cmd_t and "tcp:3001" in cmd_t:
            self.reverse_active = True
            return CommandResult(cmd_t, 0, b"3001\n")
        if "force-stop" in cmd_t:
            if self.fail_force_stop:
                return CommandResult(cmd_t, 1, b"", b"am force-stop failed\n")
            return CommandResult(cmd_t, 0, b"")
        if "am" in cmd_t and "start" in cmd_t:
            if self.fail_start_activity:
                return CommandResult(cmd_t, 1, b"", b"am start failed\n")
            return CommandResult(cmd_t, 0, b"Starting: Intent\n")
        if "run-as" in cmd_t and "ls" in cmd_t:
            return CommandResult(cmd_t, 0, b"FlutterSharedPreferences.xml\n")
        if "run-as" in cmd_t and "cat" in cmd_t and "sh" not in cmd_t:
            return CommandResult(cmd_t, 0, self.prefs_xml_bytes)
        if "run-as" in cmd_t and "cat > shared_prefs/FlutterSharedPreferences.xml" in joined:
            if self.fail_write_prefs and input_bytes is not None and b"expired.invalid.jwt" not in input_bytes:
                return CommandResult(cmd_t, 1, b"", b"Permission denied writing prefs\n")
            if input_bytes is not None:
                self.prefs_xml_bytes = input_bytes
            return CommandResult(cmd_t, 0, b"")
        if "uiautomator" in cmd_t and "dump" in cmd_t:
            if self.idle_error:
                return CommandResult(cmd_t, 0, b"ERROR: could not get idle state.\n")
            return CommandResult(cmd_t, 0, b"UI hierchary dumped to: /sdcard/uidump_e2e.xml\n")
        if "cat" in cmd_t and "/sdcard/uidump_e2e.xml" in cmd_t:
            if self.idle_error:
                return CommandResult(cmd_t, 1, b"", b"No such file or directory\n")
            return CommandResult(cmd_t, 0, self._current_uidump_xml().encode("utf-8"))
        if "dumpsys" in cmd_t and "window" in cmd_t:
            return CommandResult(cmd_t, 0, (self.focused_window + "\n").encode("utf-8"))
        if "screencap" in cmd_t:
            self.screencap_observations.append(
                {
                    "reverse_active": self.reverse_active,
                    "prefs_has_expired": b"expired.invalid.jwt" in self.prefs_xml_bytes,
                    "prefs_has_invalid_refresh": b"invalid.refresh.token" in self.prefs_xml_bytes,
                }
            )
            return CommandResult(cmd_t, 0, self.screencap_bytes)
        if "logcat" in cmd_t and "-c" in cmd_t:
            return CommandResult(cmd_t, 0, b"")
        if "logcat" in cmd_t and "-d" in cmd_t:
            return CommandResult(cmd_t, 0, self.logcat_stdout.encode("utf-8"))
        return CommandResult(cmd_t, 0, b"")


class TestUiLocatorAndScaling(unittest.TestCase):
    def test_parse_bounds_and_nodes_exact_partial_content_desc_and_missing(self) -> None:
        self.assertEqual(parse_bounds("[140,1400][250,1490]"), (140, 1400, 250, 1490))
        nodes = parse_uiautomator_xml(SAMPLE_UIDUMP_XML)
        self.assertEqual(len(nodes), 4)

        exact = find_node_in_xml(SAMPLE_UIDUMP_XML, text="patients", partial=False)
        self.assertIsNotNone(exact)
        self.assertEqual(exact.center, (195, 1445))

        partial_desc = find_node_in_xml(SAMPLE_UIDUMP_XML, content_desc="health records", partial=True)
        self.assertIsNotNone(partial_desc)
        self.assertEqual(partial_desc.center, (360, 1420))

        missing = find_node_in_xml(SAMPLE_UIDUMP_XML, label="NonExistentWidget")
        self.assertIsNone(missing)

    def test_idle_state_error_falls_back_gracefully_and_scales_720x1520_and_1080x2400(self) -> None:
        runner = FakeAdbRunner(idle_error=True)
        client = AdbClient("efe59a450606", runner=runner)

        dump = dump_ui(client)
        self.assertFalse(dump.available)
        self.assertEqual(dump.reason, "could not get idle state")
        dump_cmds = [c[0] for c in runner.calls if "uiautomator" in c[0]]
        self.assertEqual(len(dump_cmds), 3)
        self.assertIn("--compressed", dump_cmds[0])
        self.assertIn("--compressed", dump_cmds[1])
        self.assertNotIn("--compressed", dump_cmds[2])

        target = COORDINATE_REGISTRY["bottom_nav_patients"]  # (195, 1445)
        loc_720 = HybridUiLocator(client, 720, 1520).resolve_target(target)
        self.assertEqual(loc_720.method, "coord_fallback")
        self.assertEqual((loc_720.x, loc_720.y), (195, 1445))

        loc_1080 = HybridUiLocator(client, 1080, 2400).resolve_target(target)
        self.assertEqual(loc_1080.method, "coord_fallback")
        self.assertEqual((loc_1080.x, loc_1080.y), scale_coordinates(195, 1445, 1080, 2400))
        self.assertEqual((loc_1080.x, loc_1080.y), (292, 2282))

    def test_uiautomator_success_takes_priority_over_fallback(self) -> None:
        runner = FakeAdbRunner(idle_error=False)
        client = AdbClient("efe59a450606", runner=runner)
        locator = HybridUiLocator(client, 720, 1520)

        res = locator.resolve_target(COORDINATE_REGISTRY["patient_profile_view_health_records"])
        self.assertEqual(res.method, "uiautomator")
        self.assertTrue(res.xml_available)
        self.assertEqual((res.x, res.y), (360, 1420))

    def test_mock_string_detector_catches_all_forbidden_strings(self) -> None:
        for mock_str in MOCK_FORBIDDEN_STRINGS:
            xml = f"<hierarchy><node text='{mock_str}' bounds='[0,0][100,100]' /></hierarchy>"
            self.assertIn(mock_str, find_mock_strings(xml))
            with self.assertRaises(MockDataLeakError):
                assert_no_mock_strings(xml)

        clean_xml = "<hierarchy><node text='Patient Blood CBC Report' bounds='[0,0][100,100]' /></hierarchy>"
        self.assertEqual(find_mock_strings(clean_xml), [])
        assert_no_mock_strings(clean_xml)


class TestLogcatAndPrefsAndGuards(unittest.TestCase):
    def test_logcat_scanner_fails_on_all_forbidden_patterns_and_redacts_tokens(self) -> None:
        for pattern in LOGCAT_FORBIDDEN_PATTERNS:
            raw = (
                f"01-01 10:00:00.100 E/flutter: Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.abc.def "
                f"{pattern} while loading\n"
            )
            scan = scan_logcat_text(raw)
            self.assertFalse(scan.passed, f"Expected failure for pattern {pattern}")
            self.assertEqual(len(scan.violations), 1)
            self.assertNotIn("eyJhbGciOiJIUzI1NiJ9", scan.redacted_log)
            self.assertIn("Bearer [REDACTED]", scan.redacted_log)

        clean = scan_logcat_text(
            '01-01 10:00:01.000 D/ApiClient: {"accessToken":"eyJhbGciOiJIUzI1NiJ9.aaa.bbb"} GET /api/v1/doctors/patients\n'
        )
        self.assertTrue(clean.passed)
        self.assertEqual(clean.violations, [])
        self.assertNotIn("aaa.bbb", clean.redacted_log)
        self.assertIn('"accessToken":"[REDACTED]"', clean.redacted_log)

    def test_phone_and_otp_redaction_and_dry_run_no_file_without_plan_out(self) -> None:
        uuid_a = "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4"
        ts = "01-01 10:00:00.100"
        sample = (
            f"{ts} I/Auth: patient={uuid_a} e164=+16505550003 spaced=+1 650-555-0003 "
            f"fmt=(650) 555-0003 dashed=650-555-0003 local1=09876543210 local2=9876543210 "
            f"jwt=eyJ.patientA.tok "
            f'{{"phone":"+16505550004","mobile":"9876543210","otp":"123456","code":"654321","pin":"9999"}} '
            f'<string name="flutter.careid_doctor_phone">+16505550003</string>'
        )
        redacted = redact_sensitive_text(sample)
        self.assertIn(uuid_a, redacted)
        self.assertIn(ts, redacted)
        for secret in (
            "+16505550003",
            "+1 650-555-0003",
            "(650) 555-0003",
            "650-555-0003",
            "09876543210",
            "9876543210",
            "+16505550004",
            "123456",
            "654321",
            "9999",
            "eyJ.patientA.tok",
        ):
            self.assertNotIn(secret, redacted, f"Expected {secret!r} to be redacted")
        self.assertIn("[REDACTED_PHONE]", redacted)
        self.assertIn("[REDACTED_JWT]", redacted)
        self.assertIn('<string name="flutter.careid_doctor_phone">[REDACTED_PHONE]</string>', redacted)

        cfg = HarnessConfig(doctor_phone="9876543210", otp="123456", skip_login=False)
        plan = generate_dry_run_plan(build_scenarios(cfg), serial=cfg.serial, evidence_dir="unused")
        serialized = json.dumps(plan)
        self.assertNotIn("9876543210", serialized)
        self.assertNotIn("123456", serialized)
        self.assertIn("<REDACTED_PHONE>", serialized)
        self.assertIn("<REDACTED_OTP>", serialized)

    def test_shared_prefs_mutation_path_a_and_path_b_and_redaction(self) -> None:
        mutated_a = mutate_shared_prefs_xml(
            SAMPLE_SHARED_PREFS_XML,
            access_token="expired.invalid.jwt",
            refresh_token="",
        )
        self.assertIn(f'name="{KEY_ACCESS_TOKEN}">expired.invalid.jwt<', mutated_a)
        self.assertIn(f'name="{KEY_REFRESH_TOKEN}"', mutated_a)
        self.assertNotIn("refresh.secret.token.999", mutated_a)
        self.assertIn("doc-uuid-001", mutated_a)

        mutated_a_removed = mutate_shared_prefs_xml(
            SAMPLE_SHARED_PREFS_XML,
            access_token="expired.invalid.jwt",
            remove_refresh=True,
        )
        self.assertNotIn(KEY_REFRESH_TOKEN, mutated_a_removed)

        mutated_b = mutate_shared_prefs_xml(
            SAMPLE_SHARED_PREFS_XML,
            access_token="expired.invalid.jwt",
            refresh_token="invalid.refresh.token",
        )
        self.assertIn(f'name="{KEY_REFRESH_TOKEN}">invalid.refresh.token<', mutated_b)

        redacted_xml = redact_sensitive_text(SAMPLE_SHARED_PREFS_XML)
        self.assertNotIn("sig123456", redacted_xml)
        self.assertNotIn("refresh.secret.token.999", redacted_xml)
        self.assertNotIn("+16505550003", redacted_xml)

    def test_redact_sensitive_text_all_13_phone_formats_and_preserves_uuids_and_timestamps(self) -> None:
        all_13_phones = (
            "+16505550004",
            "+919876543210",
            "+1 650 555 0004",
            "+91 98765 43210",
            "+1-650-555-0004",
            "650-555-0004",
            "(650) 555-0004",
            "+1 (650) 555-0004",
            "9876543210",
            "98765 43210",
            "98765-43210",
            "09876543210",
            "16505550004",
        )
        uuid_val = "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4"
        iso_ts = "2026-12-01T13:35:38.123Z"
        logcat_ts = "12-01 13:35:38.123"

        for phone in all_13_phones:
            out = redact_sensitive_text(f"phone={phone} ok")
            self.assertEqual(
                out,
                "phone=[REDACTED_PHONE] ok",
                f"Expected full redaction for {phone!r}, got {out!r}",
            )

        self.assertEqual(
            redact_sensitive_text(f"{logcat_ts} {uuid_val} {iso_ts} +16505550004 200"),
            f"{logcat_ts} {uuid_val} {iso_ts} [REDACTED_PHONE] 200",
        )

    def test_scan_logcat_text_redacts_all_13_phone_formats_and_preserves_safe_tokens(self) -> None:
        all_13_phones = (
            "+16505550004",
            "+919876543210",
            "+1 650 555 0004",
            "+91 98765 43210",
            "+1-650-555-0004",
            "650-555-0004",
            "(650) 555-0004",
            "+1 (650) 555-0004",
            "9876543210",
            "98765 43210",
            "98765-43210",
            "09876543210",
            "16505550004",
        )
        uuid_val = "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4"
        iso_ts = "2026-12-01T13:35:38.123Z"
        logcat_ts = "12-01 13:35:38.123"

        lines = [
            f"{logcat_ts} I/Auth: uuid={uuid_val} at={iso_ts} phone=+16505550004",
            f"{logcat_ts} E/AndroidRuntime: FATAL EXCEPTION phone={all_13_phones[-1]} p2={all_13_phones[7]}",
        ]
        for idx, phone in enumerate(all_13_phones):
            lines.append(f"{logcat_ts} D/Input: item_{idx}={phone}")

        scan = scan_logcat_text("\n".join(lines))
        self.assertFalse(scan.passed)
        self.assertEqual(len(scan.violations), 1)
        self.assertIn(uuid_val, scan.redacted_log)
        self.assertIn(iso_ts, scan.redacted_log)
        self.assertEqual(scan.redacted_log.count(logcat_ts), len(lines))
        for phone in all_13_phones:
            self.assertNotIn(phone, scan.redacted_log)
            self.assertNotIn(phone, scan.violations[0])
        for chunk in ("650", "98765", "43210", "555-0004"):
            self.assertNotIn(chunk, scan.redacted_log)
            self.assertNotIn(chunk, scan.violations[0])

    def test_adb_client_input_text_failure_redacts_raw_and_escaped_secrets(self) -> None:
        def failing_runner(
            cmd: Sequence[str],
            input_bytes: Optional[bytes] = None,
            timeout: float = 30.0,
        ) -> CommandResult:
            arg = cmd[-1]
            return CommandResult(
                args=tuple(cmd),
                returncode=1,
                stderr_bytes=f"bad input {arg}".encode("utf-8"),
            )

        def failing_raw_echo_runner(
            raw_text: str,
        ):
            def _run(
                cmd: Sequence[str],
                input_bytes: Optional[bytes] = None,
                timeout: float = 30.0,
            ) -> CommandResult:
                return CommandResult(
                    args=tuple(cmd),
                    returncode=1,
                    stdout_bytes=f"failed typing {raw_text} via shell input text {cmd[-1]}".encode("utf-8"),
                )

            return _run

        phone_cases = (
            "+1 (650) 555-0004",
            "98765 43210",
            "98765-43210",
            "16505550004",
            "(650) 555-0004",
            "+91 98765 43210",
        )
        for phone in phone_cases:
            for runner in (failing_runner, failing_raw_echo_runner(phone)):
                client = AdbClient("efe59a450606", runner=runner)
                with self.assertRaises(AdbError) as ctx:
                    client.input_text(phone)
                msg = str(ctx.exception)
                self.assertIn("[REDACTED", msg)
                self.assertNotIn(phone, msg)
                for fragment in ("650", "555", "0004", "98765", "43210", "16505550004", "%s", "\\("):
                    self.assertNotIn(fragment, msg, f"Leaked {fragment!r} in {msg!r}")

        # OTP and JWT redaction on input_text failure
        for secret, forbidden in (
            ("123456", ("123456",)),
            ("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJkb2MifQ.sig123456", ("eyJhbGciOiJIUzI1NiJ9", "sig123456")),
        ):
            for runner in (failing_runner, failing_raw_echo_runner(secret)):
                client = AdbClient("efe59a450606", runner=runner)
                with self.assertRaises(AdbError) as ctx:
                    client.input_text(secret)
                msg = str(ctx.exception)
                self.assertIn("[REDACTED", msg)
                for f in forbidden:
                    self.assertNotIn(f, msg)

        # Direct _adb calls with escaped or single-string `shell input text`
        direct_client = AdbClient("efe59a450606", runner=failing_runner)
        for args in (
            ["shell", "input", "text", "+1%s\\(650\\)%s555-0004"],
            ["shell", "input text +1%s\\(650\\)%s555-0004"],
        ):
            with self.assertRaises(AdbError) as ctx:
                direct_client._adb(args)
            msg = str(ctx.exception)
            self.assertIn("[REDACTED", msg)
            for fragment in ("650", "555", "0004", "%s", "\\("):
                self.assertNotIn(fragment, msg)

    def test_reverse_tunnel_guard_restores_unconditionally_on_exception(self) -> None:
        runner = FakeAdbRunner()
        client = AdbClient("efe59a450606", runner=runner)

        with self.assertRaises(RuntimeError):
            with ReverseTunnelGuard(client) as guard:
                self.assertTrue(guard.removed)
                self.assertFalse(runner.reverse_active)
                raise RuntimeError("simulated network error assertion failure")

        self.assertTrue(runner.reverse_active)
        self.assertTrue(guard.restored)

    def test_shared_prefs_backup_guard_restores_exact_bytes_on_exception(self) -> None:
        runner = FakeAdbRunner()
        client = AdbClient("efe59a450606", runner=runner)
        original_snapshot = runner.prefs_xml_bytes

        with tempfile.TemporaryDirectory() as tmp:
            backup_file = Path(tmp) / "prefs_backup.xml"
            with self.assertRaises(RuntimeError):
                with SharedPrefsBackupGuard(client, backup_path=backup_file) as guard:
                    self.assertTrue(backup_file.exists())
                    guard.inject_401_path_a("expired.invalid.jwt")
                    self.assertNotEqual(runner.prefs_xml_bytes, original_snapshot)
                    self.assertIn(b"expired.invalid.jwt", runner.prefs_xml_bytes)
                    raise RuntimeError("simulated mid-test crash")

            self.assertTrue(guard.restored)
            self.assertIsNone(guard.restore_error)
            self.assertEqual(runner.prefs_xml_bytes, original_snapshot)
            self.assertFalse(backup_file.exists())

    def test_shared_prefs_backup_guard_preserves_backup_and_original_exception(self) -> None:
        # Case 1: write_shared_prefs_xml fails during __exit__ -> backup_path preserved and restored=False
        runner_fail_write = FakeAdbRunner(fail_write_prefs=True)
        client_fail_write = AdbClient("efe59a450606", runner=runner_fail_write)
        with tempfile.TemporaryDirectory() as tmp:
            backup_file = Path(tmp) / "prefs_backup_preserved.xml"
            guard = SharedPrefsBackupGuard(client_fail_write, backup_path=backup_file)
            with self.assertRaises(AdbError):
                with guard:
                    guard.inject_401_path_a("expired.invalid.jwt")
            self.assertFalse(guard.restored)
            self.assertIsNotNone(guard.restore_error)
            self.assertTrue(backup_file.exists())

        # Case 2: force_stop + start_activity fail during __exit__ when body raises RuntimeError
        # -> RuntimeError is NOT masked and write_shared_prefs_xml still restores original bytes.
        runner_fail_lifecycle = FakeAdbRunner(fail_force_stop=True, fail_start_activity=True)
        client_fail_lifecycle = AdbClient("efe59a450606", runner=runner_fail_lifecycle)
        original_snapshot = runner_fail_lifecycle.prefs_xml_bytes
        with tempfile.TemporaryDirectory() as tmp:
            backup_file = Path(tmp) / "prefs_backup_ok.xml"
            with self.assertRaises(RuntimeError) as ctx:
                with SharedPrefsBackupGuard(client_fail_lifecycle, backup_path=backup_file) as guard:
                    # Inject directly via write_shared_prefs_xml to simulate mutated state before crash
                    client_fail_lifecycle.write_shared_prefs_xml(b"<map><string name='x'>expired.invalid.jwt</string></map>")
                    raise RuntimeError("original assertion failure")
            self.assertEqual(str(ctx.exception), "original assertion failure")
            self.assertTrue(guard.restored)
            self.assertEqual(runner_fail_lifecycle.prefs_xml_bytes, original_snapshot)
            self.assertFalse(backup_file.exists())

    def test_preflight_and_mounted_screencap_checks(self) -> None:
        runner = FakeAdbRunner(reverse_initially_missing=True)
        client = AdbClient("efe59a450606", runner=runner)

        preflight = client.run_preflight(auto_restore_reverse=True)
        self.assertTrue(preflight.passed)
        self.assertEqual((preflight.width, preflight.height), (720, 1520))
        self.assertEqual(parse_wm_size("Physical size: 720x1520\nOverride size: 1080x2400"), (1080, 2400))

        with tempfile.TemporaryDirectory() as tmp:
            sc = client.capture_mounted_screenshot("T1-F4-01-S5", "patient a records!", tmp)
            self.assertTrue(sc.valid)
            self.assertGreater(sc.size_bytes, 10240)
            self.assertTrue(Path(sc.path).exists())

            # Fail when wrong activity is focused and require_main_activity=True
            runner.focused_window = "mCurrentFocus=Window{111 u0 com.android.launcher3/.Launcher}"
            with self.assertRaises(AdbError):
                client.capture_mounted_screenshot("T1-F4-01-S5", "wrong_focus", tmp)

            # Succeed for PrintSpooler when require_main_activity=False
            runner.focused_window = "mCurrentFocus=Window{222 u0 com.android.printspooler/.ui.PrintActivity}"
            sc_print = client.capture_mounted_screenshot(
                "T1-F7-05-S1", "viewer_print_sheet", tmp, require_main_activity=False
            )
            self.assertTrue(sc_print.valid)

            # Fail when screenshot too small
            runner.focused_window = "mCurrentFocus=Window{fa76684 u0 com.careid.doctor/.MainActivity}"
            runner.screencap_bytes = PNG_MAGIC + b"tiny"
            with self.assertRaises(AdbError):
                client.capture_mounted_screenshot("T1-F4-01-S5", "too_small", tmp)


class TestDryRunAndScenarios(unittest.TestCase):
    def test_matrix_adb_and_both_1_to_1_parity(self) -> None:
        matrix_path = Path(_TOOL_DIR) / "test_matrix.json"
        matrix = json.loads(matrix_path.read_text(encoding="utf-8"))
        matrix_adb_cases = [
            c for c in matrix["cases"] if c["surface"] in ("adb", "both")
        ]
        matrix_api_only_ids = {
            c["runnerId"] for c in matrix["cases"] if c["surface"] == "api"
        }
        self.assertEqual(len(matrix_adb_cases), 52)

        scenarios = build_scenarios(HarnessConfig())
        self.assertEqual(len(scenarios), 52)
        scenario_ids = [s.scenario_id for s in scenarios]
        self.assertEqual(len(set(scenario_ids)), 52)

        matrix_by_id = {c["runnerId"]: c for c in matrix_adb_cases}
        self.assertEqual(set(scenario_ids), set(matrix_by_id.keys()))
        self.assertTrue(set(scenario_ids).isdisjoint(matrix_api_only_ids))

        for sc in scenarios:
            mc = matrix_by_id[sc.scenario_id]
            self.assertEqual(sc.tier, mc["tier"], f"Tier mismatch for {sc.scenario_id}")
            self.assertEqual(sc.feature_area, mc["featureArea"], f"featureArea mismatch for {sc.scenario_id}")
            self.assertGreater(len(sc.steps), 0, f"Empty steps in {sc.scenario_id}")
            for step in sc.steps:
                if step.target_key is not None:
                    self.assertIn(
                        step.target_key,
                        COORDINATE_REGISTRY,
                        f"Unknown target_key {step.target_key!r} in {step.step_id}",
                    )

    def test_cli_dry_run_tier_all_generates_valid_plan_with_zero_adb_calls(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            plan_path = Path(tmp) / "plan.json"
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = adb_e2e_harness.main(
                    [
                        "--dry-run",
                        "--tier",
                        "all",
                        "--serial",
                        "efe59a450606",
                        "--evidence-dir",
                        tmp,
                        "--plan-out",
                        str(plan_path),
                    ]
                )
            self.assertEqual(rc, 0)
            self.assertTrue(plan_path.exists())
            plan = json.loads(plan_path.read_text(encoding="utf-8"))
            self.assertEqual(plan["mode"], "dry_run")
            self.assertEqual(plan["serial"], "efe59a450606")
            self.assertEqual(plan["baseline_resolution"], "720x1520")
            self.assertEqual(plan["target_resolution"], "720x1520")
            self.assertEqual(plan["total_scenarios"], 52)
            self.assertEqual(plan["tier_counts"], {"1": 25, "2": 15, "3": 7, "4": 5})
            self.assertGreater(plan["total_steps"], 100)
            self.assertEqual(len(plan["coordinate_validations"]), len(COORDINATE_REGISTRY))

            scenario_ids = {s["scenario_id"] for s in plan["scenarios"]}
            for required_id in ("T1-F1-05", "T1-F3-02", "T2-F2-05", "T3-PAIR-01", "T4-RW-01", "T4-RW-05"):
                self.assertIn(required_id, scenario_ids)
            for api_only_id in ("T1-F1-03", "T1-F3-01", "T2-F2-04", "T3-PAIR-05"):
                self.assertNotIn(api_only_id, scenario_ids)

    def test_cli_dry_run_skip_login_and_scaled_resolution(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = adb_e2e_harness.main(
                    [
                        "--dry-run",
                        "--tier",
                        "1",
                        "--skip-login",
                        "--resolution",
                        "1080x2400",
                        "--evidence-dir",
                        tmp,
                    ]
                )
            self.assertEqual(rc, 0)
            # Without --plan-out, dry-run must write zero files to disk
            self.assertEqual(list(Path(tmp).iterdir()), [])
            stdout_text = buf.getvalue()
            first_line, json_body = stdout_text.split("\n", 1)
            self.assertIn("plan_file=stdout_only", first_line)

            plan = json.loads(json_body)
            self.assertEqual(plan["target_resolution"], "1080x2400")
            self.assertEqual(plan["tier_counts"], {"1": 25, "2": 0, "3": 0, "4": 0})
            t1_login = next(s for s in plan["scenarios"] if s["scenario_id"] == "T1-F1-05")
            self.assertEqual(t1_login["steps"][0]["action"], "launch_app")
            self.assertEqual(len(t1_login["steps"]), 7)

    def test_assert_no_mocks_and_assert_screen_unverified_on_idle_error(self) -> None:
        sc = DeviceScenario(
            scenario_id="TEST-UNVERIFIED-1",
            tier=1,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Idle error unverified test",
            description="Test non-silent unverified behavior when uiautomator dump fails",
            steps=(
                DeviceStep(
                    step_id="TEST-UNVERIFIED-1-S1",
                    action="assert_no_mocks",
                    description="Check no mocks",
                ),
                DeviceStep(
                    step_id="TEST-UNVERIFIED-1-S2",
                    action="assert_screen",
                    expected_labels=("Not available",),
                    description="Check screen label",
                ),
            ),
        )

        # Non-strict mode: marks unverified (never passed), captures screenshots
        runner = FakeAdbRunner(idle_error=True)
        client = AdbClient("efe59a450606", runner=runner)
        with tempfile.TemporaryDirectory() as tmp:
            cfg = HarnessConfig(serial="efe59a450606", evidence_dir=tmp, strict_ui_xml=False)
            summary = execute_scenarios([sc], cfg, client=client, sleep_fn=lambda _: None)
            self.assertEqual(summary["passed"], 0)
            self.assertEqual(summary["failed"], 0)
            self.assertEqual(summary["unverified"], 1)
            self.assertEqual(summary["scenarios"][0]["status"], "unverified")
            for step_res in summary["scenarios"][0]["steps"]:
                self.assertEqual(step_res["status"], "unverified")
                self.assertFalse(step_res["xml_available"])
                self.assertIsNotNone(step_res["screenshot"])
                self.assertTrue(Path(step_res["screenshot"]["path"]).exists())

        # Strict mode: fails explicitly when XML is unavailable
        runner_strict = FakeAdbRunner(idle_error=True)
        client_strict = AdbClient("efe59a450606", runner=runner_strict)
        with tempfile.TemporaryDirectory() as tmp:
            cfg_strict = HarnessConfig(serial="efe59a450606", evidence_dir=tmp, strict_ui_xml=True)
            summary_strict = execute_scenarios([sc], cfg_strict, client=client_strict, sleep_fn=lambda _: None)
            self.assertEqual(summary_strict["passed"], 0)
            self.assertEqual(summary_strict["failed"], 1)
            self.assertIn("strict mode", summary_strict["scenarios"][0]["error"])

    def test_guards_capture_pre_restore_evidence(self) -> None:
        guard_scenarios = [
            DeviceScenario(
                scenario_id="TEST-GUARDS-1",
                tier=2,
                feature_area="F2-AUTHZ-ISOLATION",
                title="Guard pre-restore verification",
                description="Verify offline and 401 Path A/B capture evidence before restore",
                steps=(
                    DeviceStep(
                        step_id="TEST-GUARDS-1-S1",
                        action="reverse_offline_retry",
                        guard_mode="reverse_offline",
                        target_key="timeline_retry_btn",
                        description="Offline retry check",
                        screenshot_slug="offline_retry",
                    ),
                    DeviceStep(
                        step_id="TEST-GUARDS-1-S2",
                        action="inject_401_path_a",
                        guard_mode="401_path_a",
                        description="401 Path A check",
                        screenshot_slug="path_a",
                    ),
                    DeviceStep(
                        step_id="TEST-GUARDS-1-S3",
                        action="inject_401_path_b",
                        guard_mode="401_path_b",
                        description="401 Path B check",
                        screenshot_slug="path_b",
                    ),
                ),
            )
        ]

        runner = FakeAdbRunner(idle_error=False)
        client = AdbClient("efe59a450606", runner=runner)
        with tempfile.TemporaryDirectory() as tmp:
            cfg = HarnessConfig(serial="efe59a450606", evidence_dir=tmp)
            summary = execute_scenarios(guard_scenarios, cfg, client=client, sleep_fn=lambda _: None)
            self.assertEqual(summary["failed"], 0)
            self.assertEqual(summary["passed"], 1)

            # Verify screencap happened while reverse_active == False, and while 401 prefs were injected
            self.assertTrue(any(obs["reverse_active"] is False for obs in runner.screencap_observations))
            self.assertTrue(
                any(
                    obs["prefs_has_expired"] is True and obs["prefs_has_invalid_refresh"] is False
                    for obs in runner.screencap_observations
                )
            )
            self.assertTrue(
                any(
                    obs["prefs_has_expired"] is True and obs["prefs_has_invalid_refresh"] is True
                    for obs in runner.screencap_observations
                )
            )

            # Verify /medical-records route navigation was dispatched during 401 injection
            route_cmds = [
                c[0]
                for c in runner.calls
                if "am" in c[0] and "start" in c[0] and "/medical-records" in c[0]
            ]
            self.assertEqual(len(route_cmds), 2)

            # Verify pre-restore screenshots exist and original state restored
            self.assertTrue((Path(tmp) / "TEST-GUARDS-1-S1_offline_retry_before_restore.png").exists())
            self.assertTrue((Path(tmp) / "TEST-GUARDS-1-S1_offline_retry.png").exists())
            self.assertTrue((Path(tmp) / "TEST-GUARDS-1-S2_path_a.png").exists())
            self.assertTrue((Path(tmp) / "TEST-GUARDS-1-S3_path_b.png").exists())
            self.assertTrue(runner.reverse_active)
            self.assertEqual(runner.prefs_xml_bytes, SAMPLE_SHARED_PREFS_XML.encode("utf-8"))

        # Verify 401 injection fails if expected UI cues are absent from XML
        bad_runner = FakeAdbRunner(idle_error=False, uidump_override=SAMPLE_UIDUMP_XML)
        bad_client = AdbClient("efe59a450606", runner=bad_runner)
        with tempfile.TemporaryDirectory() as tmp:
            cfg = HarnessConfig(serial="efe59a450606", evidence_dir=tmp)
            summary_bad = execute_scenarios(guard_scenarios[:1], cfg, client=bad_client, sleep_fn=lambda _: None)
            self.assertEqual(summary_bad["failed"], 1)
            self.assertTrue(bad_runner.reverse_active)

    def test_execute_scenarios_with_mock_runner(self) -> None:
        runner = FakeAdbRunner(idle_error=False)
        client = AdbClient("efe59a450606", runner=runner)
        with tempfile.TemporaryDirectory() as tmp:
            cfg = HarnessConfig(serial="efe59a450606", evidence_dir=tmp, skip_login=True, tier="4")
            scenarios = filter_scenarios(build_scenarios(cfg), "4")
            summary = execute_scenarios(scenarios, cfg, client=client, sleep_fn=lambda _: None)
            self.assertEqual(summary["failed"], 0)
            self.assertEqual(summary["unverified"], 0)
            self.assertEqual(summary["passed"], len(scenarios))
            self.assertTrue((Path(tmp) / "adb_e2e_summary.json").exists())
            self.assertTrue(runner.reverse_active)
            self.assertEqual(runner.prefs_xml_bytes, SAMPLE_SHARED_PREFS_XML.encode("utf-8"))

    def test_execute_scenarios_fails_on_logcat_regression(self) -> None:
        runner = FakeAdbRunner(idle_error=False)
        runner.logcat_stdout = "01-01 10:00:00.000 E/flutter: GET http://127.0.0.1:3001/api/v1/api/v1/attachments/file/x.pdf 404\n"
        client = AdbClient("efe59a450606", runner=runner)
        with tempfile.TemporaryDirectory() as tmp:
            cfg = HarnessConfig(serial="efe59a450606", evidence_dir=tmp, skip_login=True, tier="1")
            scenarios = filter_scenarios(build_scenarios(cfg), "1")[:1]
            summary = execute_scenarios(scenarios, cfg, client=client, sleep_fn=lambda _: None)
            self.assertEqual(summary["failed"], 1)
            self.assertEqual(summary["scenarios"][0]["status"], "failed")
            self.assertIn("/api/v1/api/v1", summary["scenarios"][0]["error"])


if __name__ == "__main__":
    unittest.main()
