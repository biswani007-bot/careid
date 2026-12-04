"""Hybrid UIAutomator XML locator + 720x1520 proportional coordinate fallback.

Zero external dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import re
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from typing import Iterable, Optional, Sequence

from adb_client import AdbClient


BASE_WIDTH = 720
BASE_HEIGHT = 1520
DEFAULT_UIDUMP_PATH = "/sdcard/uidump_e2e.xml"

_BOUNDS_RE = re.compile(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]")

MOCK_FORBIDDEN_STRINGS: tuple[str, ...] = (
    "Routine Cleaning & Exam",
    "Comprehensive Eye Exam",
    "Contact Lens Fitting",
    "MEDCOR CLINICAL LABS",
    "Lipid Panel",
    "Atorvastatin",
    "Doe, John",
    "Eliza R. Vance",
    "Eleanor Thompson",
)


class MockDataLeakError(AssertionError):
    """Raised when forbidden hardcoded mock text appears in UIAutomator XML."""


def scale_coordinates(
    x_720: int,
    y_1520: int,
    actual_w: int,
    actual_h: int,
) -> tuple[int, int]:
    """Scale 720x1520 baseline coordinates proportionally to actual_w x actual_h."""
    if actual_w <= 0 or actual_h <= 0:
        raise ValueError(f"Invalid target dimensions: {actual_w}x{actual_h}")
    return (
        round(x_720 * actual_w / BASE_WIDTH),
        round(y_1520 * actual_h / BASE_HEIGHT),
    )


def find_mock_strings(
    text_or_xml: str,
    forbidden: Sequence[str] = MOCK_FORBIDDEN_STRINGS,
) -> list[str]:
    """Return any forbidden mock strings present in UI XML or visible text."""
    if not text_or_xml:
        return []
    haystack = text_or_xml.casefold()
    found: list[str] = []
    for item in forbidden:
        if item.casefold() in haystack:
            found.append(item)
    return found


def assert_no_mock_strings(
    text_or_xml: str,
    forbidden: Sequence[str] = MOCK_FORBIDDEN_STRINGS,
) -> None:
    """Assert that none of the forbidden hardcoded mock strings appear."""
    found = find_mock_strings(text_or_xml, forbidden=forbidden)
    if found:
        raise MockDataLeakError(
            f"Hardcoded mock string(s) detected in UI output: {', '.join(found)}"
        )


def parse_bounds(bounds_str: str) -> tuple[int, int, int, int]:
    """Parse Android UIAutomator bounds='[x1,y1][x2,y2]' into (x1, y1, x2, y2)."""
    match = _BOUNDS_RE.search(bounds_str or "")
    if not match:
        raise ValueError(f"Invalid UIAutomator bounds string: {bounds_str!r}")
    x1, y1, x2, y2 = (int(match.group(i)) for i in range(1, 5))
    return x1, y1, x2, y2


@dataclass(frozen=True)
class UiNode:
    text: str
    content_desc: str
    resource_id: str
    class_name: str
    bounds: tuple[int, int, int, int]
    clickable: bool = False

    @property
    def center(self) -> tuple[int, int]:
        x1, y1, x2, y2 = self.bounds
        return ((x1 + x2) // 2, (y1 + y2) // 2)


def parse_uiautomator_xml(xml_text: str) -> list[UiNode]:
    """Parse UIAutomator hierarchy XML into UiNode objects."""
    if not xml_text or "<" not in xml_text:
        return []
    xml_start = xml_text.find("<")
    cleaned = xml_text[xml_start:]
    try:
        root = ET.fromstring(cleaned)
    except ET.ParseError:
        return []

    nodes: list[UiNode] = []
    for elem in root.iter("node"):
        bounds_raw = elem.attrib.get("bounds", "")
        if not bounds_raw:
            continue
        try:
            bounds = parse_bounds(bounds_raw)
        except ValueError:
            continue
        nodes.append(
            UiNode(
                text=elem.attrib.get("text", ""),
                content_desc=elem.attrib.get("content-desc", ""),
                resource_id=elem.attrib.get("resource-id", ""),
                class_name=elem.attrib.get("class", ""),
                bounds=bounds,
                clickable=elem.attrib.get("clickable", "false").lower() == "true",
            )
        )
    return nodes


def _matches(haystack: str, needle: str, *, partial: bool) -> bool:
    if not needle:
        return False
    h = haystack.strip().casefold()
    n = needle.strip().casefold()
    if not h:
        return False
    return (n in h) if partial else (h == n)


def find_node(
    nodes: Iterable[UiNode],
    *,
    text: Optional[str] = None,
    content_desc: Optional[str] = None,
    label: Optional[str] = None,
    partial: bool = True,
) -> Optional[UiNode]:
    """Find first UiNode matching text, content-desc, or either (label), case-insensitively."""
    for node in nodes:
        if label is not None:
            if _matches(node.text, label, partial=partial) or _matches(
                node.content_desc, label, partial=partial
            ):
                return node
        if text is not None and _matches(node.text, text, partial=partial):
            return node
        if content_desc is not None and _matches(node.content_desc, content_desc, partial=partial):
            return node
    return None


def find_node_in_xml(
    xml_text: str,
    *,
    text: Optional[str] = None,
    content_desc: Optional[str] = None,
    label: Optional[str] = None,
    partial: bool = True,
) -> Optional[UiNode]:
    nodes = parse_uiautomator_xml(xml_text)
    return find_node(nodes, text=text, content_desc=content_desc, label=label, partial=partial)


@dataclass(frozen=True)
class UiDumpResult:
    available: bool
    xml_text: str = ""
    reason: str = ""
    nodes: list[UiNode] = field(default_factory=list)


def dump_ui(client: AdbClient, remote_path: str = DEFAULT_UIDUMP_PATH) -> UiDumpResult:
    """Attempt uiautomator dump (--compressed retry + uncompressed fallback) cleanly."""
    attempts: tuple[list[str], ...] = (
        ["shell", "uiautomator", "dump", "--compressed", remote_path],
        ["shell", "uiautomator", "dump", "--compressed", remote_path],
        ["shell", "uiautomator", "dump", remote_path],
    )
    last_reason = "uiautomator dump unavailable"
    saw_idle_error = False

    for cmd in attempts:
        res = client._adb(cmd, check=False)
        combined = f"{res.stdout}\n{res.stderr}".strip()
        if "could not get idle state" in combined.lower():
            saw_idle_error = True
            last_reason = "could not get idle state"
            continue
        if res.returncode == 0 and ("dumped to" in combined.lower() or remote_path in combined):
            cat_res = client._adb(["shell", "cat", remote_path], check=False)
            if cat_res.returncode == 0 and "<hierarchy" in cat_res.stdout:
                nodes = parse_uiautomator_xml(cat_res.stdout)
                if nodes:
                    return UiDumpResult(
                        available=True,
                        xml_text=cat_res.stdout,
                        reason="ok",
                        nodes=nodes,
                    )
            last_reason = "uidump xml empty or unreadable"
        elif combined:
            last_reason = combined

    if saw_idle_error:
        last_reason = "could not get idle state"
    return UiDumpResult(available=False, xml_text="", reason=last_reason, nodes=[])


@dataclass(frozen=True)
class TapTarget:
    name: str
    labels: tuple[str, ...]
    fallback_720x1520: tuple[int, int]
    partial: bool = True


# 720x1520 baseline coordinate registry (360x760 dp @ 2.0x scale on Redmi 8A)
COORDINATE_REGISTRY: dict[str, TapTarget] = {
    "login_phone_field": TapTarget("login_phone_field", ("Phone", "Doctor ID", "Mobile"), (360, 740)),
    "login_send_otp_btn": TapTarget("login_send_otp_btn", ("Send OTP", "Request OTP", "Continue"), (360, 900)),
    "otp_digits_start": TapTarget("otp_digits_start", ("OTP", "Verification Code"), (140, 620)),
    "otp_verify_btn": TapTarget("otp_verify_btn", ("Verify", "Verify OTP", "Confirm"), (360, 820)),
    "auth_success_continue_btn": TapTarget("auth_success_continue_btn", ("Continue to Dashboard", "Continue"), (360, 1260)),
    "bottom_nav_home": TapTarget("bottom_nav_home", ("Home",), (95, 1445), partial=False),
    "bottom_nav_patients": TapTarget("bottom_nav_patients", ("Patients",), (195, 1445), partial=False),
    "bottom_nav_qr": TapTarget("bottom_nav_qr", ("Scan QR", "QR"), (360, 1410)),
    "bottom_nav_schedule": TapTarget("bottom_nav_schedule", ("Schedule",), (525, 1445), partial=False),
    "bottom_nav_profile": TapTarget("bottom_nav_profile", ("Profile",), (625, 1445), partial=False),
    "patient_search_input": TapTarget("patient_search_input", ("Search patients", "Search"), (360, 250)),
    "patient_first_card": TapTarget("patient_first_card", ("Patient",), (360, 460)),
    "patient_second_card": TapTarget("patient_second_card", ("Patient",), (360, 660)),
    "patient_profile_view_health_records": TapTarget(
        "patient_profile_view_health_records",
        ("View Health Records",),
        (360, 1420),
    ),
    "timeline_search_input": TapTarget("timeline_search_input", ("Search records", "Search"), (310, 285)),
    "timeline_search_clear": TapTarget("timeline_search_clear", ("Clear", "Cancel"), (588, 285)),
    "timeline_sort_toggle": TapTarget("timeline_sort_toggle", ("Sort", "Newest", "Oldest"), (610, 210)),
    "timeline_filter_icon": TapTarget("timeline_filter_icon", ("Filter", "Filter records"), (645, 285)),
    "timeline_first_record_card": TapTarget("timeline_first_record_card", ("Record",), (360, 560)),
    "timeline_second_record_card": TapTarget("timeline_second_record_card", ("Record",), (360, 800)),
    "timeline_retry_btn": TapTarget("timeline_retry_btn", ("Retry", "Try Again"), (360, 900)),
    "chip_all_records": TapTarget("chip_all_records", ("All Records",), (110, 380)),
    "chip_medical": TapTarget("chip_medical", ("Medical",), (275, 380), partial=False),
    "chip_dental": TapTarget("chip_dental", ("Dental",), (410, 380), partial=False),
    "chip_vision": TapTarget("chip_vision", ("Vision",), (540, 380), partial=False),
    "chip_pet": TapTarget("chip_pet", ("Pet",), (650, 380), partial=False),
    "chip_clinical_notes": TapTarget("chip_clinical_notes", ("Clinical Notes",), (460, 380)),
    "chip_lab_reports": TapTarget("chip_lab_reports", ("Lab Reports",), (620, 380)),
    "filter_first_type_chip": TapTarget("filter_first_type_chip", ("Lab Report", "Medical", "Dental"), (160, 620)),
    "filter_apply_btn": TapTarget("filter_apply_btn", ("Apply Filters",), (480, 1390)),
    "filter_clear_all_btn": TapTarget("filter_clear_all_btn", ("Clear All",), (180, 1390)),
    "filter_close_btn": TapTarget("filter_close_btn", ("Close",), (650, 320)),
    "dashboard_referrals_card": TapTarget("dashboard_referrals_card", ("Referrals", "Referral"), (530, 860)),
    "patient_profile_refer_btn": TapTarget("patient_profile_refer_btn", ("Refer a Doctor", "Refer"), (360, 1340)),
    "details_open_full_doc_btn": TapTarget("details_open_full_doc_btn", ("Open Full Document",), (360, 560)),
    "details_view_pdf_btn": TapTarget("details_view_pdf_btn", ("View PDF Document",), (360, 480)),
    "details_add_addendum_btn": TapTarget("details_add_addendum_btn", ("Add Addendum",), (360, 1120)),
    "details_share_btn": TapTarget("details_share_btn", ("Share",), (585, 112)),
    "details_first_prev_report": TapTarget("details_first_prev_report", ("Previous Reports",), (360, 1180)),
    "details_back_btn": TapTarget("details_back_btn", ("Back", "Navigate up"), (64, 112)),
    "viewer_preview_btn": TapTarget("viewer_preview_btn", ("Preview",), (240, 260)),
    "viewer_download_btn": TapTarget("viewer_download_btn", ("Download",), (555, 260)),
    "viewer_print_btn": TapTarget("viewer_print_btn", ("Print",), (635, 260)),
    "viewer_next_page_btn": TapTarget("viewer_next_page_btn", ("Next", "Next page"), (440, 1360)),
    "viewer_prev_page_btn": TapTarget("viewer_prev_page_btn", ("Previous", "Previous page"), (280, 1360)),
    "viewer_zoom_in_btn": TapTarget("viewer_zoom_in_btn", ("Zoom in",), (560, 1360)),
    "viewer_zoom_out_btn": TapTarget("viewer_zoom_out_btn", ("Zoom out",), (490, 1360)),
    "viewer_back_btn": TapTarget("viewer_back_btn", ("Back", "Navigate up"), (64, 104)),
    "addendum_text_input": TapTarget("addendum_text_input", ("Enter addendum", "Addendum"), (360, 520)),
    "addendum_submit_btn": TapTarget("addendum_submit_btn", ("Save Addendum", "Submit Addendum", "Save"), (360, 1360)),
}


@dataclass(frozen=True)
class LocateResult:
    target_name: str
    method: str  # "uiautomator" | "coord_fallback"
    x: int
    y: int
    reason: str
    xml_available: bool
    mock_violations: list[str] = field(default_factory=list)


class HybridUiLocator:
    """Resolves TapTargets via UIAutomator XML first and falls back to 720x1520 scaling."""

    def __init__(self, client: AdbClient, actual_w: int = BASE_WIDTH, actual_h: int = BASE_HEIGHT) -> None:
        self.client = client
        self.actual_w = actual_w
        self.actual_h = actual_h

    def resolve_target(
        self,
        target: TapTarget,
        *,
        allow_dump: bool = True,
        check_mocks: bool = True,
    ) -> LocateResult:
        dump = dump_ui(self.client) if allow_dump else UiDumpResult(available=False, reason="dump_skipped")
        mock_violations: list[str] = []

        if dump.available:
            if check_mocks:
                mock_violations = find_mock_strings(dump.xml_text)
            for label in target.labels:
                node = find_node(dump.nodes, label=label, partial=target.partial)
                if node is not None:
                    cx, cy = node.center
                    return LocateResult(
                        target_name=target.name,
                        method="uiautomator",
                        x=cx,
                        y=cy,
                        reason=f"matched label {label!r}",
                        xml_available=True,
                        mock_violations=mock_violations,
                    )
            fallback_reason = f"label(s) {target.labels!r} not in uidump"
        else:
            fallback_reason = dump.reason or "uidump unavailable"

        fx, fy = scale_coordinates(
            target.fallback_720x1520[0],
            target.fallback_720x1520[1],
            self.actual_w,
            self.actual_h,
        )
        return LocateResult(
            target_name=target.name,
            method="coord_fallback",
            x=fx,
            y=fy,
            reason=fallback_reason,
            xml_available=dump.available,
            mock_violations=mock_violations,
        )
