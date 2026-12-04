"""ADB client, preflight checks, resilience guards, logcat scanner, and mounted-UI screencap.

Zero external dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import os
import re
import subprocess
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Optional, Sequence


PACKAGE_NAME = "com.careid.doctor"
MAIN_ACTIVITY = "com.careid.doctor/.MainActivity"
MAIN_ACTIVITY_FULL = "com.careid.doctor/com.careid.doctor.MainActivity"
PREFS_RELATIVE_PATH = "shared_prefs/FlutterSharedPreferences.xml"
KEY_ACCESS_TOKEN = "flutter.careid_doctor_access_token"
KEY_REFRESH_TOKEN = "flutter.careid_doctor_refresh_token"
REVERSE_PORT = 3001

PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
MIN_SCREENSHOT_BYTES = 10 * 1024  # > 10 KB

LOGCAT_FORBIDDEN_PATTERNS: tuple[str, ...] = (
    "Unhandled Exception",
    "EXCEPTION CAUGHT BY WIDGETS LIBRARY",
    "A RenderFlex overflowed",
    "FATAL EXCEPTION",
    "AndroidRuntime: FATAL",
    "/api/v1/api/v1",
)

_BEARER_RE = re.compile(r"(Bearer\s+)[A-Za-z0-9\-_=]+\.[A-Za-z0-9\-_=]+\.?[A-Za-z0-9\-_=]*|Bearer\s+\S+", re.IGNORECASE)
_JWT_RE = re.compile(r"\beyJ[A-Za-z0-9_\-]*\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\b")
_JSON_TOKEN_RE = re.compile(
    r'("(?:access_?token|refresh_?token|authorization|token)"\s*:\s*")([^"]*)(")',
    re.IGNORECASE,
)
_JSON_SENSITIVE_RE = re.compile(
    r'("(?:phone|mobile|otp|code|pin)"\s*:\s*")([^"]*)(")',
    re.IGNORECASE,
)
_XML_TOKEN_RE = re.compile(
    r'(<string\s+name="flutter\.careid_doctor_(?:access|refresh)_token"\s*>)([^<]*)(</string>)',
    re.IGNORECASE,
)
_XML_PHONE_RE = re.compile(
    r'(<string\s+name="[^"]*phone[^"]*"\s*>)([^<]*)(</string>)',
    re.IGNORECASE,
)
_E164_PHONE_RE = re.compile(
    r"(?<![A-Za-z0-9_-])\+(?:[1-9]\d{6,14}|[1-9]\d{0,2}(?:[ \t.\-]*\(\d{1,5}\)[ \t.\-]*|[ \t.\-]+\d{1,5})(?:[ \t.\-]?\d{2,5}){1,3})(?![A-Za-z0-9_-])"
)
_FORMATTED_PHONE_RE = re.compile(
    r"(?<![A-Za-z0-9_-])(?:\d[ \t.\-])?(?:\(\d{3}\)|\d{3})[ \t.\-]?\d{3}[ \t.\-]?\d{4}(?![A-Za-z0-9_-])"
)
_LOCAL_5_5_PHONE_RE = re.compile(r"(?<![A-Za-z0-9_-])\d{5}[ \t.\-]\d{5}(?![A-Za-z0-9_-])")
_LOCAL_PHONE_RE = re.compile(r"(?<![A-Za-z0-9_-])\d{10,11}(?![A-Za-z0-9_-])")
_WM_SIZE_RE = re.compile(r"(?:Override|Physical)\s+size:\s*(\d+)x(\d+)")


class AdbError(RuntimeError):
    """Raised when an ADB command or verification fails."""


@dataclass(frozen=True)
class CommandResult:
    args: tuple[str, ...]
    returncode: int
    stdout_bytes: bytes = b""
    stderr_bytes: bytes = b""

    @property
    def stdout(self) -> str:
        return self.stdout_bytes.decode("utf-8", errors="replace")

    @property
    def stderr(self) -> str:
        return self.stderr_bytes.decode("utf-8", errors="replace")


CommandRunner = Callable[[Sequence[str], Optional[bytes], float], CommandResult]


def default_subprocess_runner(
    cmd: Sequence[str],
    input_bytes: Optional[bytes] = None,
    timeout: float = 30.0,
) -> CommandResult:
    proc = subprocess.run(
        list(cmd),
        input=input_bytes,
        capture_output=True,
        timeout=timeout,
        check=False,
    )
    return CommandResult(
        args=tuple(cmd),
        returncode=proc.returncode,
        stdout_bytes=proc.stdout or b"",
        stderr_bytes=proc.stderr or b"",
    )


def _replace_e164_phone(match: re.Match[str]) -> str:
    digits = sum(1 for ch in match.group(0) if ch.isdigit())
    return "[REDACTED_PHONE]" if 7 <= digits <= 15 else match.group(0)


def _replace_formatted_phone(match: re.Match[str]) -> str:
    digits = sum(1 for ch in match.group(0) if ch.isdigit())
    return "[REDACTED_PHONE]" if digits in (10, 11) else match.group(0)


def redact_sensitive_text(text: str) -> str:
    """Strip Bearer tokens, raw JWTs, JSON/XML sensitive fields, and phone numbers."""
    redacted = _BEARER_RE.sub("Bearer [REDACTED]", text)
    redacted = _JWT_RE.sub("[REDACTED_JWT]", redacted)
    redacted = _JSON_TOKEN_RE.sub(r"\1[REDACTED]\3", redacted)
    redacted = _JSON_SENSITIVE_RE.sub(r"\1[REDACTED]\3", redacted)
    redacted = _XML_TOKEN_RE.sub(r"\1[REDACTED]\3", redacted)
    redacted = _XML_PHONE_RE.sub(r"\1[REDACTED_PHONE]\3", redacted)
    redacted = _E164_PHONE_RE.sub(_replace_e164_phone, redacted)
    redacted = _FORMATTED_PHONE_RE.sub(_replace_formatted_phone, redacted)
    redacted = _LOCAL_5_5_PHONE_RE.sub("[REDACTED_PHONE]", redacted)
    redacted = _LOCAL_PHONE_RE.sub("[REDACTED_PHONE]", redacted)
    return redacted


def parse_wm_size(output: str) -> tuple[int, int]:
    """Parse `adb shell wm size` output, preferring Override size if present."""
    override_match = re.search(r"Override\s+size:\s*(\d+)x(\d+)", output)
    if override_match:
        return int(override_match.group(1)), int(override_match.group(2))
    physical_match = re.search(r"Physical\s+size:\s*(\d+)x(\d+)", output)
    if physical_match:
        return int(physical_match.group(1)), int(physical_match.group(2))
    fallback_match = _WM_SIZE_RE.search(output)
    if fallback_match:
        return int(fallback_match.group(1)), int(fallback_match.group(2))
    raise AdbError(f"Unable to parse display resolution from wm size output: {output!r}")


@dataclass(frozen=True)
class LogcatScanResult:
    passed: bool
    violations: list[str]
    redacted_log: str


def scan_logcat_text(raw_log: str, patterns: Sequence[str] = LOGCAT_FORBIDDEN_PATTERNS) -> LogcatScanResult:
    """Scan logcat text for fatal/regression patterns and return redacted log output."""
    redacted = redact_sensitive_text(raw_log)
    violations: list[str] = []
    for line in redacted.splitlines():
        for pattern in patterns:
            if pattern in line:
                violations.append(f"{pattern}: {line.strip()}")
                break
    return LogcatScanResult(
        passed=len(violations) == 0,
        violations=violations,
        redacted_log=redacted,
    )


@dataclass(frozen=True)
class PreflightResult:
    serial: str
    device_state: str
    width: int
    height: int
    package_installed: bool
    reverse_active: bool
    run_as_prefs_accessible: bool
    checks: dict[str, str] = field(default_factory=dict)

    @property
    def passed(self) -> bool:
        return (
            self.device_state == "device"
            and self.width > 0
            and self.height > 0
            and self.package_installed
            and self.reverse_active
            and self.run_as_prefs_accessible
        )


@dataclass(frozen=True)
class ScreencapResult:
    path: str
    size_bytes: int
    focused_window: str
    valid: bool


def mutate_shared_prefs_xml(
    xml_text: str,
    *,
    access_token: Optional[str] = None,
    refresh_token: Optional[str] = None,
    remove_refresh: bool = False,
) -> str:
    """Safely update access/refresh token entries in FlutterSharedPreferences.xml."""
    try:
        root = ET.fromstring(xml_text)
    except ET.ParseError as exc:
        raise AdbError(f"Invalid FlutterSharedPreferences.xml: {exc}") from exc

    if root.tag != "map":
        raise AdbError(f"Unexpected root XML tag {root.tag!r}; expected 'map'")

    def _set_string_key(key_name: str, value: str) -> None:
        for child in root.findall("string"):
            if child.attrib.get("name") == key_name:
                child.text = value
                return
        elem = ET.SubElement(root, "string", {"name": key_name})
        elem.text = value

    def _remove_key(key_name: str) -> None:
        for child in list(root):
            if child.attrib.get("name") == key_name:
                root.remove(child)

    if access_token is not None:
        _set_string_key(KEY_ACCESS_TOKEN, access_token)

    if remove_refresh:
        _remove_key(KEY_REFRESH_TOKEN)
    elif refresh_token is not None:
        _set_string_key(KEY_REFRESH_TOKEN, refresh_token)

    serialized = ET.tostring(root, encoding="unicode")
    return "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n" + serialized + "\n"


_ADB_SHELL_ESCAPE_CHARS = ("&", "|", ";", "<", ">", "(", ")", "$", "`", '"', "'", "*", "?")


def _escape_adb_input_text(text: str) -> str:
    """Escape text for `adb shell input text`."""
    escaped = text.replace("%", "\\%")
    escaped = escaped.replace(" ", "%s")
    for ch in _ADB_SHELL_ESCAPE_CHARS:
        escaped = escaped.replace(ch, "\\" + ch)
    return escaped


def _unescape_adb_input_text(escaped: str) -> str:
    """Reverse `_escape_adb_input_text` for redaction inspection."""
    unescaped = escaped
    for ch in _ADB_SHELL_ESCAPE_CHARS:
        unescaped = unescaped.replace("\\" + ch, ch)
    unescaped = re.sub(r"(?<!\\)%s", " ", unescaped)
    unescaped = unescaped.replace("\\%", "%")
    return unescaped


def _classify_redacted_input(raw_text: str) -> str:
    redacted = redact_sensitive_text(raw_text)
    if redacted in ("[REDACTED_PHONE]", "[REDACTED_JWT]", "Bearer [REDACTED]"):
        return redacted
    return "[REDACTED_INPUT]"


class AdbClient:
    """Thin wrapper over ADB CLI commands with injectable command runner."""

    def __init__(
        self,
        serial: str = "efe59a450606",
        runner: CommandRunner = default_subprocess_runner,
    ) -> None:
        self.serial = serial
        self.runner = runner

    def _adb(
        self,
        args: Sequence[str],
        *,
        input_bytes: Optional[bytes] = None,
        timeout: float = 30.0,
        check: bool = True,
    ) -> CommandResult:
        cmd = ["adb", "-s", self.serial, *args]
        res = self.runner(cmd, input_bytes, timeout)
        if check and res.returncode != 0:
            raw_err = res.stderr.strip() or res.stdout.strip()
            safe_err = redact_sensitive_text(raw_err)
            display_args = list(args)
            if len(display_args) >= 4 and display_args[:3] == ["shell", "input", "text"]:
                escaped_input = " ".join(display_args[3:])
                unescaped_input = _unescape_adb_input_text(escaped_input)
                marker = _classify_redacted_input(unescaped_input)
                display_args = [*display_args[:3], marker]
                for secret_variant in (escaped_input, unescaped_input):
                    if len(secret_variant) >= 4:
                        safe_err = safe_err.replace(secret_variant, marker)
            elif len(display_args) >= 2 and display_args[0] == "shell" and display_args[1].startswith("input text "):
                escaped_input = display_args[1][len("input text ") :]
                unescaped_input = _unescape_adb_input_text(escaped_input)
                marker = _classify_redacted_input(unescaped_input)
                display_args[1] = f"input text {marker}"
                for secret_variant in (escaped_input, unescaped_input):
                    if len(secret_variant) >= 4:
                        safe_err = safe_err.replace(secret_variant, marker)
            safe_err = re.sub(r"(\bshell\s+input\s+text\s+)(?!\[REDACTED)\S+", r"\1[REDACTED_INPUT]", safe_err)
            safe_cmd = redact_sensitive_text(" ".join(["adb", "-s", self.serial, *display_args]))
            raise AdbError(f"ADB command failed ({safe_cmd}): rc={res.returncode} {safe_err}")
        return res

    def run_preflight(self, *, auto_restore_reverse: bool = True) -> PreflightResult:
        checks: dict[str, str] = {}

        state_res = self._adb(["get-state"], check=False)
        device_state = state_res.stdout.strip()
        checks["get_state"] = device_state
        if state_res.returncode != 0 or device_state != "device":
            raise AdbError(f"Device {self.serial} is not ready (get-state={device_state!r})")

        wm_res = self._adb(["shell", "wm", "size"])
        width, height = parse_wm_size(wm_res.stdout)
        checks["wm_size"] = f"{width}x{height}"

        pkg_res = self._adb(["shell", "pm", "list", "packages", "com.careid"])
        package_installed = f"package:{PACKAGE_NAME}" in pkg_res.stdout.splitlines()
        checks["package_installed"] = str(package_installed)
        if not package_installed:
            raise AdbError(f"Package {PACKAGE_NAME} not installed on {self.serial}")

        rev_res = self._adb(["reverse", "--list"])
        reverse_active = f"tcp:{REVERSE_PORT}" in rev_res.stdout
        if not reverse_active and auto_restore_reverse:
            self._adb(["reverse", f"tcp:{REVERSE_PORT}", f"tcp:{REVERSE_PORT}"])
            rev_res = self._adb(["reverse", "--list"])
            reverse_active = f"tcp:{REVERSE_PORT}" in rev_res.stdout
        checks["reverse_list"] = rev_res.stdout.strip()
        if not reverse_active:
            raise AdbError(f"ADB reverse tcp:{REVERSE_PORT} is not active on {self.serial}")

        prefs_res = self._adb(["shell", "run-as", PACKAGE_NAME, "ls", "shared_prefs/"], check=False)
        run_as_ok = prefs_res.returncode == 0 and "FlutterSharedPreferences.xml" in prefs_res.stdout
        checks["shared_prefs"] = "accessible" if run_as_ok else f"failed (rc={prefs_res.returncode})"
        if not run_as_ok:
            raise AdbError(
                f"run-as {PACKAGE_NAME} shared_prefs/ check failed: {prefs_res.stderr.strip()}"
            )

        return PreflightResult(
            serial=self.serial,
            device_state=device_state,
            width=width,
            height=height,
            package_installed=package_installed,
            reverse_active=reverse_active,
            run_as_prefs_accessible=run_as_ok,
            checks=checks,
        )

    def clear_logcat(self) -> None:
        self._adb(["logcat", "-c"])

    def capture_and_scan_logcat(self, patterns: Sequence[str] = LOGCAT_FORBIDDEN_PATTERNS) -> LogcatScanResult:
        res = self._adb(["logcat", "-d", "-v", "time"], check=False)
        return scan_logcat_text(res.stdout, patterns=patterns)

    def get_focused_window(self) -> str:
        res = self._adb(["shell", "dumpsys", "window"])
        for line in res.stdout.splitlines():
            if "mCurrentFocus=" in line or "mFocusedApp=" in line:
                return line.strip()
        return ""

    def verify_main_activity_focused(self) -> str:
        focus_line = self.get_focused_window()
        if MAIN_ACTIVITY not in focus_line and MAIN_ACTIVITY_FULL not in focus_line:
            raise AdbError(
                f"Expected {MAIN_ACTIVITY} to be focused before screencap, got: {focus_line!r}"
            )
        return focus_line

    def capture_mounted_screenshot(
        self,
        step_id: str,
        slug: str,
        evidence_dir: str | Path,
        *,
        require_main_activity: bool = True,
    ) -> ScreencapResult:
        focused = self.verify_main_activity_focused() if require_main_activity else self.get_focused_window()
        res = self._adb(["exec-out", "screencap", "-p"])
        data = res.stdout_bytes
        if not data.startswith(PNG_MAGIC):
            raise AdbError(f"Captured screenshot for {step_id} does not start with valid PNG header")
        if len(data) <= MIN_SCREENSHOT_BYTES:
            raise AdbError(
                f"Captured screenshot for {step_id} is too small ({len(data)} bytes <= {MIN_SCREENSHOT_BYTES})"
            )

        safe_step = re.sub(r"[^A-Za-z0-9_.-]+", "_", step_id).strip("_")
        safe_slug = re.sub(r"[^A-Za-z0-9_.-]+", "_", slug).strip("_")
        out_dir = Path(evidence_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        out_path = out_dir / f"{safe_step}_{safe_slug}.png"
        out_path.write_bytes(data)
        return ScreencapResult(
            path=str(out_path),
            size_bytes=len(data),
            focused_window=focused,
            valid=True,
        )

    def tap(self, x: int, y: int) -> CommandResult:
        return self._adb(["shell", "input", "tap", str(x), str(y)])

    def swipe(self, x1: int, y1: int, x2: int, y2: int, duration_ms: int = 350) -> CommandResult:
        return self._adb(
            ["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration_ms)]
        )

    def input_text(self, text: str) -> CommandResult:
        return self._adb(["shell", "input", "text", _escape_adb_input_text(text)])

    def keyevent(self, keycode: str | int) -> CommandResult:
        return self._adb(["shell", "input", "keyevent", str(keycode)])

    def force_stop(self, package: str = PACKAGE_NAME) -> CommandResult:
        return self._adb(["shell", "am", "force-stop", package])

    def start_activity(
        self,
        route: Optional[str] = None,
        args_json: Optional[str] = None,
    ) -> CommandResult:
        cmd = ["shell", "am", "start", "-n", MAIN_ACTIVITY]
        if route is not None:
            cmd.extend(["--es", "route", route])
        if args_json is not None:
            cmd.extend(["--es", "args", args_json])
        return self._adb(cmd)

    def reverse_add(self, port: int = REVERSE_PORT) -> CommandResult:
        return self._adb(["reverse", f"tcp:{port}", f"tcp:{port}"])

    def reverse_remove(self, port: int = REVERSE_PORT) -> CommandResult:
        return self._adb(["reverse", "--remove", f"tcp:{port}"])

    def read_shared_prefs_xml(self) -> bytes:
        res = self._adb(["shell", "run-as", PACKAGE_NAME, "cat", PREFS_RELATIVE_PATH])
        if not res.stdout_bytes.strip():
            raise AdbError("FlutterSharedPreferences.xml read returned empty content")
        return res.stdout_bytes

    def write_shared_prefs_xml(self, xml_bytes: bytes) -> CommandResult:
        return self._adb(
            [
                "shell",
                "run-as",
                PACKAGE_NAME,
                "sh",
                "-c",
                f"cat > {PREFS_RELATIVE_PATH}",
            ],
            input_bytes=xml_bytes,
        )


class ReverseTunnelGuard:
    """Context manager that removes tcp:3001 reverse tunnel and unconditionally restores it."""

    def __init__(self, client: AdbClient, port: int = REVERSE_PORT) -> None:
        self.client = client
        self.port = port
        self.removed = False
        self.restored = False

    def __enter__(self) -> "ReverseTunnelGuard":
        self.client.reverse_remove(self.port)
        self.removed = True
        return self

    def __exit__(self, exc_type, exc_val, exc_tb) -> bool:
        try:
            self.client.reverse_add(self.port)
            self.restored = True
        finally:
            pass
        return False


class SharedPrefsBackupGuard:
    """Context manager backing up FlutterSharedPreferences.xml and restoring on exit."""

    def __init__(
        self,
        client: AdbClient,
        *,
        backup_path: Optional[str | Path] = None,
        relaunch_on_restore: bool = True,
    ) -> None:
        self.client = client
        self.backup_path = Path(backup_path) if backup_path else None
        self.relaunch_on_restore = relaunch_on_restore
        self.original_bytes: Optional[bytes] = None
        self.restored = False
        self.restore_error: Optional[str] = None

    def __enter__(self) -> "SharedPrefsBackupGuard":
        self.original_bytes = self.client.read_shared_prefs_xml()
        if self.backup_path is not None:
            self.backup_path.parent.mkdir(parents=True, exist_ok=True)
            self.backup_path.write_bytes(self.original_bytes)
            try:
                os.chmod(self.backup_path, 0o600)
            except OSError:
                pass
        return self

    def apply_xml(self, xml_text: str, *, force_stop: bool = True, relaunch: bool = True) -> None:
        if force_stop:
            self.client.force_stop()
        self.client.write_shared_prefs_xml(xml_text.encode("utf-8"))
        if relaunch:
            self.client.start_activity()

    def inject_401_path_a(self, expired_access_token: str = "expired.invalid.jwt") -> None:
        """Set expired access_token + empty refresh_token so ApiClient returns inline 401."""
        if self.original_bytes is None:
            raise AdbError("SharedPrefsBackupGuard must be entered before mutating preferences")
        mutated = mutate_shared_prefs_xml(
            self.original_bytes.decode("utf-8"),
            access_token=expired_access_token,
            refresh_token="",
        )
        self.apply_xml(mutated, force_stop=True, relaunch=True)

    def inject_401_path_b(
        self,
        expired_access_token: str = "expired.invalid.jwt",
        invalid_refresh_token: str = "invalid.refresh.token",
    ) -> None:
        """Set expired access_token + non-empty invalid refresh_token so ApiClient redirects to /login."""
        if self.original_bytes is None:
            raise AdbError("SharedPrefsBackupGuard must be entered before mutating preferences")
        mutated = mutate_shared_prefs_xml(
            self.original_bytes.decode("utf-8"),
            access_token=expired_access_token,
            refresh_token=invalid_refresh_token,
        )
        self.apply_xml(mutated, force_stop=True, relaunch=True)

    def __exit__(self, exc_type, exc_val, exc_tb) -> bool:
        cleanup_error: Optional[Exception] = None
        try:
            if self.original_bytes is not None:
                try:
                    self.client.force_stop()
                except Exception as exc:
                    cleanup_error = exc

                try:
                    self.client.write_shared_prefs_xml(self.original_bytes)
                    self.restored = True
                except Exception as exc:
                    self.restored = False
                    self.restore_error = str(exc)
                    if cleanup_error is None:
                        cleanup_error = exc

                if self.restored and self.relaunch_on_restore:
                    try:
                        self.client.start_activity()
                    except Exception as exc:
                        if cleanup_error is None:
                            cleanup_error = exc
        finally:
            if self.restored and self.backup_path is not None and self.backup_path.exists():
                try:
                    self.backup_path.unlink()
                except OSError:
                    pass

        if cleanup_error is not None and exc_type is None:
            raise cleanup_error
        return False
