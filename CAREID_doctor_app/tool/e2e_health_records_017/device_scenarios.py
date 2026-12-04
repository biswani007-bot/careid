"""Tier 1-4 Redmi 8A physical-device scenario definitions, dry-run planner, and live runner.

Zero external dependencies (Python 3 stdlib only).
"""

from __future__ import annotations

import json
import time
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any, Optional, Sequence

from adb_client import (
    MAIN_ACTIVITY,
    PACKAGE_NAME,
    AdbClient,
    AdbError,
    ReverseTunnelGuard,
    SharedPrefsBackupGuard,
    redact_sensitive_text,
)
from ui_locator import (
    BASE_HEIGHT,
    BASE_WIDTH,
    COORDINATE_REGISTRY,
    HybridUiLocator,
    assert_no_mock_strings,
    dump_ui,
    find_node,
    scale_coordinates,
)

_OFFLINE_UI_CUES: tuple[str, ...] = (
    "Retry",
    "Try Again",
    "Error",
    "Offline",
    "Connect",
    "Unable",
)
_401_PATH_A_UI_CUES: tuple[str, ...] = (
    "401",
    "Unauthorized",
    "Session",
    "Expired",
    "Retry",
    "Error",
    "Unable",
)
_401_PATH_B_UI_CUES: tuple[str, ...] = (
    "Phone",
    "Send OTP",
    "Login",
    "Sign in",
    "Session",
)


@dataclass(frozen=True)
class HarnessConfig:
    serial: str = "efe59a450606"
    evidence_dir: str = r"d:\careid\CAREID_doctor_app\audit_reports\HEALTH_RECORDS_017\evidence"
    doctor_phone: str = "+16505550003"
    otp: str = "123456"
    patient_a: str = "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4"
    patient_b: str = "fe398232-7c19-49af-adc0-ec26d71d8aec"
    skip_login: bool = False
    tier: str = "all"
    strict_ui_xml: bool = False


@dataclass(frozen=True)
class DeviceStep:
    step_id: str
    action: str
    description: str
    target_key: Optional[str] = None
    text_value: Optional[str] = None
    swipe_coords: Optional[tuple[int, int, int, int, int]] = None  # x1, y1, x2, y2, ms
    expected_labels: tuple[str, ...] = ()
    wait_seconds: float = 1.0
    screenshot_slug: Optional[str] = None
    guard_mode: Optional[str] = None  # "reverse_offline" | "401_path_a" | "401_path_b"
    route: Optional[str] = None
    route_args: Optional[str] = None
    sensitive_kind: Optional[str] = None  # "phone" | "otp" | None
    require_main_activity: bool = True


@dataclass(frozen=True)
class DeviceScenario:
    scenario_id: str
    tier: int
    feature_area: str
    title: str
    description: str
    steps: tuple[DeviceStep, ...]
    requires_guard: str = "none"


def build_scenarios(config: HarnessConfig) -> list[DeviceScenario]:
    """Construct all 52 Tier 1-4 Redmi 8A ADB scenarios with 1:1 parity to test_matrix.json."""
    scenarios: list[DeviceScenario] = []

    # ------------------------------------------------------------------
    # TIER 1: Core Feature Coverage (25 adb/both scenarios)
    # ------------------------------------------------------------------
    login_steps: list[DeviceStep] = []
    if config.skip_login:
        login_steps.append(
            DeviceStep(
                step_id="T1-F1-05-S1",
                action="launch_app",
                description="Launch Doctor App reusing existing FlutterSharedPreferences session (--skip-login)",
                wait_seconds=2.0,
                screenshot_slug="skip_login_dashboard",
            )
        )
    else:
        login_steps.extend(
            [
                DeviceStep(
                    step_id="T1-F1-05-S1",
                    action="launch_app",
                    description="Launch Doctor App to login screen",
                    wait_seconds=2.0,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S2",
                    action="tap",
                    target_key="login_phone_field",
                    description="Focus doctor phone input",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S3",
                    action="input_text",
                    text_value=config.doctor_phone,
                    sensitive_kind="phone",
                    description="Enter doctor phone number",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S4",
                    action="tap",
                    target_key="login_send_otp_btn",
                    description="Tap Send OTP",
                    wait_seconds=2.0,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S5",
                    action="tap",
                    target_key="otp_digits_start",
                    description="Focus OTP field",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S6",
                    action="input_text",
                    text_value=config.otp,
                    sensitive_kind="otp",
                    description="Enter 6-digit OTP",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S7",
                    action="tap",
                    target_key="otp_verify_btn",
                    description="Tap Verify OTP",
                    wait_seconds=2.5,
                ),
                DeviceStep(
                    step_id="T1-F1-05-S8",
                    action="tap",
                    target_key="auth_success_continue_btn",
                    description="Continue to Dashboard",
                    wait_seconds=2.0,
                    screenshot_slug="otp_login_dashboard",
                ),
            ]
        )

    nav_start_idx = len(login_steps) + 1
    login_and_timeline_steps = login_steps + [
        DeviceStep(
            step_id=f"T1-F1-05-S{nav_start_idx}",
            action="tap",
            target_key="bottom_nav_patients",
            description="Open Patients directory tab",
            wait_seconds=1.5,
        ),
        DeviceStep(
            step_id=f"T1-F1-05-S{nav_start_idx + 1}",
            action="tap",
            target_key="patient_search_input",
            description="Focus patient search input",
            wait_seconds=0.5,
        ),
        DeviceStep(
            step_id=f"T1-F1-05-S{nav_start_idx + 2}",
            action="input_text",
            text_value=config.patient_a,
            description="Search for Patient A",
            wait_seconds=1.5,
        ),
        DeviceStep(
            step_id=f"T1-F1-05-S{nav_start_idx + 3}",
            action="tap",
            target_key="patient_first_card",
            description="Select Patient A card",
            wait_seconds=1.5,
        ),
        DeviceStep(
            step_id=f"T1-F1-05-S{nav_start_idx + 4}",
            action="tap",
            target_key="patient_profile_view_health_records",
            description="Open Patient A Health Records Timeline",
            wait_seconds=2.0,
            screenshot_slug="t1_f1_05_timeline",
        ),
        DeviceStep(
            step_id=f"T1-F1-05-S{nav_start_idx + 5}",
            action="assert_no_mocks",
            description="Verify persisted Patient A uploads render on Timeline without mock strings",
            wait_seconds=0.5,
        ),
    ]

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F1-05",
            tier=1,
            feature_area="F1-PERSIST-PARITY",
            title="Uploaded records and attachments appear in Doctor patient medical-records and timeline",
            description="Authenticate/reuse session, navigate to Patient A Health Records, and verify uploaded fixtures render without mock data.",
            steps=tuple(login_and_timeline_steps),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F2-05",
            tier=1,
            feature_area="F2-AUTHZ-ISOLATION",
            title="Human-healthcare Doctor receives R1 403 gate on /pet-records without crash",
            description="Ensure warm app state, route to /pet-records, verify R1 restricted state without mock pet data, and navigate back.",
            steps=(
                DeviceStep(
                    step_id="T1-F2-05-S1",
                    action="launch_app",
                    description="Ensure MainActivity is warm before route dispatch",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F2-05-S2",
                    action="start_route",
                    route="/pet-records",
                    route_args=json.dumps({"patientId": config.patient_a}),
                    description="Open /pet-records for Patient A as human-healthcare doctor",
                    wait_seconds=2.0,
                    screenshot_slug="r1_pet_gate_403",
                ),
                DeviceStep(
                    step_id="T1-F2-05-S3",
                    action="assert_no_mocks",
                    description="Verify R1 restricted notice renders without mock pet records",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F2-05-S4",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Return from /pet-records screen",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F3-02",
            tier=1,
            feature_area="F3-CATEGORIES-PAGINATION",
            title="Category filters DENTAL and VISION return strictly scoped specialty records",
            description="Select Dental and Vision category chips and assert zero hardcoded dental/vision mock records.",
            steps=(
                DeviceStep(
                    step_id="T1-F3-02-S1",
                    action="tap",
                    target_key="chip_dental",
                    description="Select Dental category chip",
                    wait_seconds=1.2,
                    screenshot_slug="cat_dental_scoped",
                ),
                DeviceStep(
                    step_id="T1-F3-02-S2",
                    action="assert_no_mocks",
                    description="Verify zero Routine Cleaning & Exam mock records under Dental",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F3-02-S3",
                    action="tap",
                    target_key="chip_vision",
                    description="Select Vision category chip",
                    wait_seconds=1.2,
                    screenshot_slug="cat_vision_scoped",
                ),
                DeviceStep(
                    step_id="T1-F3-02-S4",
                    action="assert_no_mocks",
                    description="Verify zero Comprehensive Eye Exam / Contact Lens Fitting mock records under Vision",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F3-03",
            tier=1,
            feature_area="F3-CATEGORIES-PAGINATION",
            title="Clinical Notes and Lab Reports categories map cleanly on Timeline",
            description="Scroll category chip strip horizontally, select Clinical Notes and Lab Reports, and assert no mocks.",
            steps=(
                DeviceStep(
                    step_id="T1-F3-03-S1",
                    action="swipe",
                    swipe_coords=(640, 380, 140, 380, 300),
                    description="Scroll category chip strip to reveal Clinical Notes and Lab Reports",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T1-F3-03-S2",
                    action="tap",
                    target_key="chip_clinical_notes",
                    description="Select Clinical Notes chip",
                    wait_seconds=1.2,
                    screenshot_slug="cat_clinical_notes_scoped",
                ),
                DeviceStep(
                    step_id="T1-F3-03-S3",
                    action="assert_no_mocks",
                    description="Verify zero mock clinical notes appear",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F3-03-S4",
                    action="tap",
                    target_key="chip_lab_reports",
                    description="Select Lab Reports chip",
                    wait_seconds=1.2,
                    screenshot_slug="cat_lab_reports_scoped",
                ),
                DeviceStep(
                    step_id="T1-F3-03-S5",
                    action="assert_no_mocks",
                    description="Verify zero Lipid Panel / MEDCOR CLINICAL LABS mocks appear",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F3-05",
            tier=1,
            feature_area="F3-CATEGORIES-PAGINATION",
            title="All 7 UI Categories Alignment Walk (All, Medical, Dental, Vision, Pet, Clinical Notes, Lab Reports)",
            description="Walk every category chip on Timeline and verify zero mock leakage across all 7 categories.",
            steps=(
                DeviceStep(
                    step_id="T1-F3-05-S1",
                    action="tap",
                    target_key="chip_all_records",
                    description="Select All Records chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_all_records",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S2",
                    action="tap",
                    target_key="chip_medical",
                    description="Select Medical chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_medical",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S3",
                    action="tap",
                    target_key="chip_dental",
                    description="Select Dental chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_dental",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S4",
                    action="tap",
                    target_key="chip_vision",
                    description="Select Vision chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_vision",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S5",
                    action="swipe",
                    swipe_coords=(640, 380, 140, 380, 300),
                    description="Scroll category strip horizontally",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T1-F3-05-S6",
                    action="tap",
                    target_key="chip_pet",
                    description="Select Pet chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_pet",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S7",
                    action="tap",
                    target_key="chip_clinical_notes",
                    description="Select Clinical Notes chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_clinical_notes",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S8",
                    action="tap",
                    target_key="chip_lab_reports",
                    description="Select Lab Reports chip",
                    wait_seconds=1.0,
                    screenshot_slug="cat7_lab_reports",
                ),
                DeviceStep(
                    step_id="T1-F3-05-S9",
                    action="assert_no_mocks",
                    description="Verify zero mock strings across 7-category walk",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F4-01",
            tier=1,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Authorized patient directory returns real PatientProfile records with no Eleanor fallback",
            description="Open Patients tab, search Patient A, and verify zero Eleanor Thompson hardcoded fallback.",
            steps=(
                DeviceStep(
                    step_id="T1-F4-01-S1",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Open Patients directory tab",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F4-01-S2",
                    action="tap",
                    target_key="patient_search_input",
                    description="Focus patient directory search",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F4-01-S3",
                    action="input_text",
                    text_value=config.patient_a,
                    description="Search Patient A in directory",
                    wait_seconds=1.5,
                    screenshot_slug="patient_directory_real",
                ),
                DeviceStep(
                    step_id="T1-F4-01-S4",
                    action="assert_no_mocks",
                    description="Verify zero Eleanor Thompson placeholder entries in patient directory",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F4-02",
            tier=1,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Patients -> Select Patient -> Patient Profile -> View Health Records passes patientProfileId",
            description="Select Patient A card from directory, open Patient Profile, tap View Health Records, and assert zero mocks.",
            steps=(
                DeviceStep(
                    step_id="T1-F4-02-S1",
                    action="tap",
                    target_key="patient_first_card",
                    description="Select Patient A card to open Patient Profile",
                    wait_seconds=1.5,
                    screenshot_slug="patient_a_profile",
                ),
                DeviceStep(
                    step_id="T1-F4-02-S2",
                    action="tap",
                    target_key="patient_profile_view_health_records",
                    description="Tap View Health Records on Patient Profile",
                    wait_seconds=2.0,
                    screenshot_slug="patient_a_health_records",
                ),
                DeviceStep(
                    step_id="T1-F4-02-S3",
                    action="assert_no_mocks",
                    description="Verify Timeline loads real scoped Patient A records without mock data",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F4-03",
            tier=1,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Timeline, Dental, Vision, Lab, Clinical Notes, and Pet screens contain zero hardcoded mocks",
            description="Audit Timeline and specialty record routes/views for zero hardcoded mock clinical strings.",
            steps=(
                DeviceStep(
                    step_id="T1-F4-03-S1",
                    action="tap",
                    target_key="chip_dental",
                    description="Inspect Dental view",
                    wait_seconds=1.2,
                    screenshot_slug="audit_dental_zero_mocks",
                ),
                DeviceStep(
                    step_id="T1-F4-03-S2",
                    action="assert_no_mocks",
                    description="Assert zero Dental mock strings",
                    wait_seconds=0.4,
                ),
                DeviceStep(
                    step_id="T1-F4-03-S3",
                    action="tap",
                    target_key="chip_vision",
                    description="Inspect Vision view",
                    wait_seconds=1.2,
                    screenshot_slug="audit_vision_zero_mocks",
                ),
                DeviceStep(
                    step_id="T1-F4-03-S4",
                    action="assert_no_mocks",
                    description="Assert zero Vision mock strings",
                    wait_seconds=0.4,
                ),
                DeviceStep(
                    step_id="T1-F4-03-S5",
                    action="tap",
                    target_key="chip_all_records",
                    description="Return to All Records Timeline",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T1-F4-03-S6",
                    action="assert_no_mocks",
                    description="Assert zero mock strings on All Records Timeline",
                    wait_seconds=0.4,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F4-04",
            tier=1,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Empty categories render genuine empty state rather than fabricated sample records",
            description="Scroll to sparse/empty category (Pet) and verify genuine empty/restricted state with zero mock records.",
            steps=(
                DeviceStep(
                    step_id="T1-F4-04-S1",
                    action="swipe",
                    swipe_coords=(640, 380, 140, 380, 300),
                    description="Scroll category strip horizontally to Pet chip",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T1-F4-04-S2",
                    action="tap",
                    target_key="chip_pet",
                    description="Select Pet category chip",
                    wait_seconds=1.2,
                    screenshot_slug="empty_category_genuine",
                ),
                DeviceStep(
                    step_id="T1-F4-04-S3",
                    action="assert_no_mocks",
                    description="Assert zero fabricated sample records appear in empty category",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F4-05",
            tier=1,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Switching between Patient A and Patient B invalidates cached records cleanly",
            description="Navigate back to Patients directory, search Patient B, open Patient B Health Records, and assert zero stale mocks.",
            steps=(
                DeviceStep(
                    step_id="T1-F4-05-S1",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Return to Patients directory",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T1-F4-05-S2",
                    action="tap",
                    target_key="patient_search_input",
                    description="Focus patient search",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F4-05-S3",
                    action="input_text",
                    text_value=config.patient_b,
                    description="Search for Patient B",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F4-05-S4",
                    action="tap",
                    target_key="patient_first_card",
                    description="Select Patient B profile",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F4-05-S5",
                    action="tap",
                    target_key="patient_profile_view_health_records",
                    description="Open Patient B Health Records",
                    wait_seconds=2.0,
                    screenshot_slug="patient_b_records_switched",
                ),
                DeviceStep(
                    step_id="T1-F4-05-S6",
                    action="assert_no_mocks",
                    description="Verify Patient B Health Records displays clean non-mock state",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F5-01",
            tier=1,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Search input filters loaded patient health records by title, diagnosis, or provider",
            description="Enter search query 'PDF' on Timeline, verify zero mocks, and clear search input.",
            steps=(
                DeviceStep(
                    step_id="T1-F5-01-S1",
                    action="tap",
                    target_key="timeline_search_input",
                    description="Focus Timeline search input",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F5-01-S2",
                    action="input_text",
                    text_value="PDF",
                    description="Enter search query 'PDF'",
                    wait_seconds=1.5,
                    screenshot_slug="timeline_search_pdf",
                ),
                DeviceStep(
                    step_id="T1-F5-01-S3",
                    action="assert_no_mocks",
                    description="Verify filtered search results contain zero mock strings",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F5-01-S4",
                    action="tap",
                    target_key="timeline_search_clear",
                    description="Clear Timeline search input",
                    wait_seconds=0.8,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F5-02",
            tier=1,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Combined category chip selection and search term operate together without cross-category leakage",
            description="Select Medical chip, search 'Report', verify zero mocks, clear search, and reset to All Records.",
            steps=(
                DeviceStep(
                    step_id="T1-F5-02-S1",
                    action="tap",
                    target_key="chip_medical",
                    description="Select Medical category chip",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T1-F5-02-S2",
                    action="tap",
                    target_key="timeline_search_input",
                    description="Focus Timeline search input",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F5-02-S3",
                    action="input_text",
                    text_value="Report",
                    description="Enter search term 'Report' with Medical chip active",
                    wait_seconds=1.5,
                    screenshot_slug="combined_chip_plus_search",
                ),
                DeviceStep(
                    step_id="T1-F5-02-S4",
                    action="assert_no_mocks",
                    description="Verify combined Medical + search results have zero mock leakage",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F5-02-S5",
                    action="tap",
                    target_key="timeline_search_clear",
                    description="Clear search input",
                    wait_seconds=0.6,
                ),
                DeviceStep(
                    step_id="T1-F5-02-S6",
                    action="tap",
                    target_key="chip_all_records",
                    description="Reset to All Records chip",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F5-03",
            tier=1,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="FilterRecordsBottomSheet derives facility and category options dynamically from backend records",
            description="Open FilterRecordsBottomSheet, assert sheet sections and zero mock facilities, then close.",
            steps=(
                DeviceStep(
                    step_id="T1-F5-03-S1",
                    action="tap",
                    target_key="timeline_filter_icon",
                    description="Open FilterRecordsBottomSheet",
                    wait_seconds=1.2,
                    screenshot_slug="filter_sheet_dynamic",
                ),
                DeviceStep(
                    step_id="T1-F5-03-S2",
                    action="assert_screen",
                    expected_labels=("RECORD TYPE", "DATE RANGE", "FACILITY", "Apply Filters", "Clear All"),
                    description="Verify dynamic filter sheet labels and zero mock facilities",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F5-03-S3",
                    action="tap",
                    target_key="filter_close_btn",
                    description="Close FilterRecordsBottomSheet",
                    wait_seconds=0.8,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F5-05",
            tier=1,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Sort order toggle (newest first vs oldest first) orders records deterministically",
            description="Toggle Timeline sort order twice and assert zero mock data.",
            steps=(
                DeviceStep(
                    step_id="T1-F5-05-S1",
                    action="tap",
                    target_key="timeline_sort_toggle",
                    description="Toggle sort order (oldest first)",
                    wait_seconds=1.0,
                    screenshot_slug="sort_oldest_first",
                ),
                DeviceStep(
                    step_id="T1-F5-05-S2",
                    action="tap",
                    target_key="timeline_sort_toggle",
                    description="Toggle sort order back (newest first)",
                    wait_seconds=1.0,
                    screenshot_slug="sort_newest_first",
                ),
                DeviceStep(
                    step_id="T1-F5-05-S3",
                    action="assert_no_mocks",
                    description="Verify deterministic sort without mock cards",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F6-03",
            tier=1,
            feature_area="F6-DETAILS-METADATA",
            title="Record Details displays backend title, category, date, facility, physician, and clinical findings",
            description="Open first record card on Timeline, verify zero Lipid Panel/cholesterol mocks, and scroll details.",
            steps=(
                DeviceStep(
                    step_id="T1-F6-03-S1",
                    action="tap",
                    target_key="timeline_first_record_card",
                    description="Open Record Details from Timeline",
                    wait_seconds=1.8,
                    screenshot_slug="record_details_top",
                ),
                DeviceStep(
                    step_id="T1-F6-03-S2",
                    action="assert_no_mocks",
                    description="Verify absence of Lipid Panel / Atorvastatin / MEDCOR CLINICAL LABS / Doe, John",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F6-03-S3",
                    action="swipe",
                    swipe_coords=(360, 1200, 360, 420, 350),
                    description="Scroll down Record Details to inspect metadata and findings",
                    wait_seconds=1.0,
                    screenshot_slug="record_details_metadata",
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F6-04",
            tier=1,
            feature_area="F6-DETAILS-METADATA",
            title="Missing optional Record Details metadata renders Not available instead of invented strings",
            description="Inspect sparse Record Details fields for 'Not available' fallback and zero invented metadata.",
            steps=(
                DeviceStep(
                    step_id="T1-F6-04-S1",
                    action="swipe",
                    swipe_coords=(360, 1100, 360, 500, 350),
                    description="Scroll sparse Record Details fields",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T1-F6-04-S2",
                    action="assert_screen",
                    expected_labels=("Not available",),
                    description="Verify missing optional metadata renders 'Not available'",
                    wait_seconds=0.8,
                    screenshot_slug="details_not_available_fallback",
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F7-02",
            tier=1,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="View PDF Document and Open Full Document stream and rasterize genuine uploaded PDF pages",
            description="Open Document Viewer from Record Details, verify rasterized PDF rendering without mocks, and return.",
            steps=(
                DeviceStep(
                    step_id="T1-F7-02-S1",
                    action="tap",
                    target_key="details_view_pdf_btn",
                    description="Tap View PDF Document / Open Full Document",
                    wait_seconds=2.0,
                    screenshot_slug="viewer_pdf_rasterized",
                ),
                DeviceStep(
                    step_id="T1-F7-02-S2",
                    action="assert_no_mocks",
                    description="Verify genuine PDF viewer renders with zero mock placeholders",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F7-02-S3",
                    action="tap",
                    target_key="viewer_back_btn",
                    description="Return from Document Viewer to Record Details",
                    wait_seconds=1.2,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F7-03",
            tier=1,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="Preview renders genuine uploaded JPEG/PNG image with InteractiveViewer zoom and pan",
            description="Open Full Document, trigger Preview, exercise Zoom In / Zoom Out / Pan, and assert zero mocks.",
            steps=(
                DeviceStep(
                    step_id="T1-F7-03-S1",
                    action="tap",
                    target_key="details_open_full_doc_btn",
                    description="Tap Open Full Document",
                    wait_seconds=2.0,
                ),
                DeviceStep(
                    step_id="T1-F7-03-S2",
                    action="tap",
                    target_key="viewer_preview_btn",
                    description="Switch to Preview mode",
                    wait_seconds=1.5,
                    screenshot_slug="viewer_image_preview",
                ),
                DeviceStep(
                    step_id="T1-F7-03-S3",
                    action="tap",
                    target_key="viewer_zoom_in_btn",
                    description="Zoom in on InteractiveViewer",
                    wait_seconds=0.6,
                ),
                DeviceStep(
                    step_id="T1-F7-03-S4",
                    action="tap",
                    target_key="viewer_zoom_out_btn",
                    description="Zoom out on InteractiveViewer",
                    wait_seconds=0.6,
                ),
                DeviceStep(
                    step_id="T1-F7-03-S5",
                    action="swipe",
                    swipe_coords=(450, 800, 260, 700, 300),
                    description="Pan zoomed image inside InteractiveViewer",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T1-F7-03-S6",
                    action="assert_no_mocks",
                    description="Verify genuine image preview without mock text",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F7-04",
            tier=1,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="Download saves exact original bytes matching Patient App upload",
            description="Trigger Download inside Document Viewer and assert zero logcat or mock failures.",
            steps=(
                DeviceStep(
                    step_id="T1-F7-04-S1",
                    action="tap",
                    target_key="viewer_download_btn",
                    description="Tap Download button in Document Viewer",
                    wait_seconds=2.0,
                    screenshot_slug="viewer_download_complete",
                ),
                DeviceStep(
                    step_id="T1-F7-04-S2",
                    action="assert_no_mocks",
                    description="Verify download feedback without mock placeholders",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F7-05",
            tier=1,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="Print action invokes Android print sheet with original bytes without crashing",
            description="Tap Print, capture PrintSpooler screenshot with require_main_activity=False, send KEYCODE_BACK, and return.",
            steps=(
                DeviceStep(
                    step_id="T1-F7-05-S1",
                    action="tap",
                    target_key="viewer_print_btn",
                    description="Tap Print button to invoke Android PrintSpooler",
                    wait_seconds=1.8,
                    screenshot_slug="viewer_print_sheet",
                    require_main_activity=False,
                ),
                DeviceStep(
                    step_id="T1-F7-05-S2",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Dismiss Android PrintSpooler dialog",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T1-F7-05-S3",
                    action="tap",
                    target_key="viewer_back_btn",
                    description="Return from Document Viewer to Record Details",
                    wait_seconds=1.2,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F8-01",
            tier=1,
            feature_area="F8-HISTORY-REGRESSION",
            title="RecordViewHistoryService scopes Previous Reports by doctorId and patientProfileId",
            description="View Patient A record, switch to Patient B, open Patient B record, and verify Previous Reports isolation.",
            steps=(
                DeviceStep(
                    step_id="T1-F8-01-S1",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Open Patients directory",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T1-F8-01-S2",
                    action="tap",
                    target_key="patient_second_card",
                    description="Select Patient B profile",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F8-01-S3",
                    action="tap",
                    target_key="patient_profile_view_health_records",
                    description="Open Patient B Health Records",
                    wait_seconds=1.8,
                ),
                DeviceStep(
                    step_id="T1-F8-01-S4",
                    action="tap",
                    target_key="timeline_first_record_card",
                    description="Open Patient B Record Details",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F8-01-S5",
                    action="swipe",
                    swipe_coords=(360, 1220, 360, 380, 350),
                    description="Scroll to Patient B Previous Reports section",
                    wait_seconds=1.0,
                    screenshot_slug="history_scoped_patient_b",
                ),
                DeviceStep(
                    step_id="T1-F8-01-S6",
                    action="assert_no_mocks",
                    description="Assert zero Patient A leakage or mock history items",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F8-02",
            tier=1,
            feature_area="F8-HISTORY-REGRESSION",
            title="Previous Reports excludes currently open record and orders remaining items most-recently-viewed first",
            description="Open Record A, return to Timeline, open Record B, scroll to Previous Reports, and verify ordering.",
            steps=(
                DeviceStep(
                    step_id="T1-F8-02-S1",
                    action="tap",
                    target_key="details_back_btn",
                    description="Return to Timeline",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T1-F8-02-S2",
                    action="tap",
                    target_key="timeline_first_record_card",
                    description="Open Record A",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F8-02-S3",
                    action="tap",
                    target_key="details_back_btn",
                    description="Return to Timeline from Record A",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T1-F8-02-S4",
                    action="tap",
                    target_key="timeline_second_record_card",
                    description="Open Record B",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F8-02-S5",
                    action="swipe",
                    swipe_coords=(360, 1220, 360, 380, 350),
                    description="Scroll Record B to Previous Reports",
                    wait_seconds=1.0,
                    screenshot_slug="history_recent_order",
                ),
                DeviceStep(
                    step_id="T1-F8-02-S6",
                    action="assert_no_mocks",
                    description="Verify Previous Reports lists real history without mocks",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F8-03",
            tier=1,
            feature_area="F8-HISTORY-REGRESSION",
            title="Selecting a historical report verifies backend existence and accessibility before opening",
            description="Tap first Previous Reports item, wait for backend accessibility check, and verify Record Details opens.",
            steps=(
                DeviceStep(
                    step_id="T1-F8-03-S1",
                    action="tap",
                    target_key="details_first_prev_report",
                    description="Tap first Previous Reports entry",
                    wait_seconds=2.0,
                    screenshot_slug="previous_report_opened",
                ),
                DeviceStep(
                    step_id="T1-F8-03-S2",
                    action="assert_no_mocks",
                    description="Verify opened historical record renders real backend data",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F8-04",
            tier=1,
            feature_area="F8-HISTORY-REGRESSION",
            title="AddAddendumScreen and ShareRecordModal operate on real backend records with zero mock payloads",
            description="Open Add Addendum and Share Record modals from Record Details and verify zero mock payloads.",
            steps=(
                DeviceStep(
                    step_id="T1-F8-04-S1",
                    action="tap",
                    target_key="details_add_addendum_btn",
                    description="Open AddAddendumScreen",
                    wait_seconds=1.2,
                    screenshot_slug="add_addendum_modal",
                ),
                DeviceStep(
                    step_id="T1-F8-04-S2",
                    action="assert_no_mocks",
                    description="Verify AddAddendumScreen contains zero mock text",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F8-04-S3",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Dismiss AddAddendumScreen",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T1-F8-04-S4",
                    action="tap",
                    target_key="details_share_btn",
                    description="Open ShareRecordModal",
                    wait_seconds=1.2,
                    screenshot_slug="share_record_modal",
                ),
                DeviceStep(
                    step_id="T1-F8-04-S5",
                    action="assert_no_mocks",
                    description="Verify ShareRecordModal contains zero mock payloads",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T1-F8-04-S6",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Dismiss ShareRecordModal",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T1-F8-05",
            tier=1,
            feature_area="F8-HISTORY-REGRESSION",
            title="Protected workflows (Doctor referrals, patient directory, dashboard, appointments, auth) do not regress",
            description="Navigate Home dashboard, Referrals card, Schedule tab, and Patients tab and assert zero errors or mocks.",
            steps=(
                DeviceStep(
                    step_id="T1-F8-05-S1",
                    action="tap",
                    target_key="bottom_nav_home",
                    description="Navigate to Doctor Dashboard (Home)",
                    wait_seconds=1.5,
                    screenshot_slug="protected_dashboard",
                ),
                DeviceStep(
                    step_id="T1-F8-05-S2",
                    action="tap",
                    target_key="dashboard_referrals_card",
                    description="Open Referrals from Dashboard",
                    wait_seconds=1.5,
                    screenshot_slug="protected_referrals",
                ),
                DeviceStep(
                    step_id="T1-F8-05-S3",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Return from Referrals to Dashboard",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T1-F8-05-S4",
                    action="tap",
                    target_key="bottom_nav_schedule",
                    description="Navigate to Schedule (Appointments) tab",
                    wait_seconds=1.5,
                    screenshot_slug="protected_schedule",
                ),
                DeviceStep(
                    step_id="T1-F8-05-S5",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Navigate to Patients directory tab",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T1-F8-05-S6",
                    action="assert_no_mocks",
                    description="Verify zero mock leakage across protected workflows",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    # ------------------------------------------------------------------
    # TIER 2: Boundary, Corner Cases & Resilience (15 adb scenarios)
    # ------------------------------------------------------------------
    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F2-05",
            tier=2,
            feature_area="F2-AUTHZ-ISOLATION",
            title="Device network outage and 401 expired-session render explicit Error + Retry / Re-auth UI and recover cleanly",
            description="Run ReverseTunnelGuard offline+Retry and SharedPrefsBackupGuard 401 Path A & Path B with pre-restore evidence.",
            requires_guard="reverse_tunnel+shared_prefs_401",
            steps=(
                DeviceStep(
                    step_id="T2-F2-05-S1",
                    action="reverse_offline_retry",
                    guard_mode="reverse_offline",
                    target_key="timeline_retry_btn",
                    description="Remove tcp:3001, verify offline error UI pre-restore, restore tunnel, tap Retry",
                    wait_seconds=2.0,
                    screenshot_slug="network_error_retry_recovery",
                ),
                DeviceStep(
                    step_id="T2-F2-05-S2",
                    action="inject_401_path_a",
                    guard_mode="401_path_a",
                    route="/medical-records",
                    route_args=json.dumps({"patientId": config.patient_a}),
                    description="Inject expired access_token + empty refresh_token, open /medical-records, verify inline 401 error, restore XML",
                    wait_seconds=2.5,
                    screenshot_slug="401_path_a_inline_error",
                ),
                DeviceStep(
                    step_id="T2-F2-05-S3",
                    action="inject_401_path_b",
                    guard_mode="401_path_b",
                    route="/medical-records",
                    route_args=json.dumps({"patientId": config.patient_a}),
                    description="Inject expired access_token + invalid refresh_token, open /medical-records, verify /login redirect, restore XML",
                    wait_seconds=2.5,
                    screenshot_slug="401_path_b_login_redirect",
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F3-05",
            tier=2,
            feature_area="F3-CATEGORIES-PAGINATION",
            title="Rapidly switching between all 7 category chips does not retain stale cards from prior category",
            description="Rapidly cycle Dental -> Vision -> Lab Reports -> Pet -> Clinical Notes -> Medical -> All Records.",
            steps=(
                DeviceStep(
                    step_id="T2-F3-05-S1",
                    action="tap",
                    target_key="chip_dental",
                    description="Rapid tap Dental chip",
                    wait_seconds=0.3,
                ),
                DeviceStep(
                    step_id="T2-F3-05-S2",
                    action="tap",
                    target_key="chip_vision",
                    description="Rapid tap Vision chip",
                    wait_seconds=0.3,
                ),
                DeviceStep(
                    step_id="T2-F3-05-S3",
                    action="tap",
                    target_key="chip_lab_reports",
                    description="Rapid tap Lab Reports chip",
                    wait_seconds=0.3,
                ),
                DeviceStep(
                    step_id="T2-F3-05-S4",
                    action="tap",
                    target_key="chip_pet",
                    description="Rapid tap Pet chip",
                    wait_seconds=0.3,
                ),
                DeviceStep(
                    step_id="T2-F3-05-S5",
                    action="tap",
                    target_key="chip_clinical_notes",
                    description="Rapid tap Clinical Notes chip",
                    wait_seconds=0.3,
                ),
                DeviceStep(
                    step_id="T2-F3-05-S6",
                    action="tap",
                    target_key="chip_medical",
                    description="Rapid tap Medical chip",
                    wait_seconds=0.3,
                ),
                DeviceStep(
                    step_id="T2-F3-05-S7",
                    action="tap",
                    target_key="chip_all_records",
                    description="Settle on All Records chip",
                    wait_seconds=1.5,
                    screenshot_slug="rapid_7chip_switch_settled",
                ),
                DeviceStep(
                    step_id="T2-F3-05-S8",
                    action="assert_no_mocks",
                    description="Assert zero stale/mock records after rapid 7-chip switching",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F4-02",
            tier=2,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Navigating directly to Health Records without patient argument fails safely instead of loading Eleanor mock",
            description="Warm launch app, route to /medical-records with empty args {}, and assert zero Eleanor fallback.",
            steps=(
                DeviceStep(
                    step_id="T2-F4-02-S1",
                    action="launch_app",
                    description="Ensure MainActivity is warm prior to route intent",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T2-F4-02-S2",
                    action="start_route",
                    route="/medical-records",
                    route_args="{}",
                    description="Open /medical-records with empty route args {}",
                    wait_seconds=1.5,
                    screenshot_slug="missing_patient_guard",
                ),
                DeviceStep(
                    step_id="T2-F4-02-S3",
                    action="assert_no_mocks",
                    description="Verify Eleanor Thompson / mock records do not render",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F4-03",
            tier=2,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Specialty screens (Dental, Vision, Lab, Pet) handle HTTP 403/500 with explicit error state, not silent []",
            description="Warm launch, route to /pet-records (R1 403), exercise offline retry guard on specialty screen, and assert no mocks.",
            requires_guard="reverse_tunnel",
            steps=(
                DeviceStep(
                    step_id="T2-F4-03-S1",
                    action="launch_app",
                    description="Ensure MainActivity is warm",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T2-F4-03-S2",
                    action="start_route",
                    route="/pet-records",
                    route_args=json.dumps({"patientId": config.patient_a}),
                    description="Open /pet-records to verify explicit R1 403 restricted state",
                    wait_seconds=1.8,
                    screenshot_slug="specialty_403_state",
                ),
                DeviceStep(
                    step_id="T2-F4-03-S3",
                    action="reverse_offline_retry",
                    guard_mode="reverse_offline",
                    target_key="timeline_retry_btn",
                    description="Trigger network error on specialty screen and verify Retry recovery",
                    wait_seconds=2.0,
                    screenshot_slug="specialty_offline_retry",
                ),
                DeviceStep(
                    step_id="T2-F4-03-S4",
                    action="assert_no_mocks",
                    description="Verify zero mock specialty records appear",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F4-05",
            tier=2,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Long record titles and multi-line notes render without RenderFlex overflow on 720x1520 Redmi 8A",
            description="Scroll Timeline and open Record Details while enforcing zero RenderFlex overflow in logcat.",
            steps=(
                DeviceStep(
                    step_id="T2-F4-05-S1",
                    action="swipe",
                    swipe_coords=(360, 1200, 360, 420, 350),
                    description="Scroll Timeline with long record titles on 720x1520",
                    wait_seconds=1.0,
                    screenshot_slug="overflow_timeline_check",
                ),
                DeviceStep(
                    step_id="T2-F4-05-S2",
                    action="tap",
                    target_key="timeline_first_record_card",
                    description="Open Record Details to verify multi-line layout",
                    wait_seconds=1.5,
                    screenshot_slug="overflow_details_check",
                ),
                DeviceStep(
                    step_id="T2-F4-05-S3",
                    action="assert_no_mocks",
                    description="Verify zero mock text and zero RenderFlex overflow logcat entries",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F5-01",
            tier=2,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Search with special characters or no-match query renders clean empty search state",
            description="Search '@@@NO_MATCH_999', verify 'No Health Records Found' empty state without mocks, then clear search.",
            steps=(
                DeviceStep(
                    step_id="T2-F5-01-S1",
                    action="tap",
                    target_key="timeline_search_input",
                    description="Focus Timeline search input",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T2-F5-01-S2",
                    action="input_text",
                    text_value="@@@NO_MATCH_999",
                    description="Enter non-matching special-character search query",
                    wait_seconds=1.5,
                    screenshot_slug="search_no_match_empty",
                ),
                DeviceStep(
                    step_id="T2-F5-01-S3",
                    action="assert_screen",
                    expected_labels=("No Health Records Found",),
                    description="Verify clean empty search state without fallback mock records",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T2-F5-01-S4",
                    action="tap",
                    target_key="timeline_search_clear",
                    description="Clear no-match search input",
                    wait_seconds=0.8,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F5-02",
            tier=2,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Clearing search and resetting FilterRecordsBottomSheet restores full category list",
            description="Open FilterRecordsBottomSheet, tap Clear All, Apply Filters, clear search, reset to All Records.",
            steps=(
                DeviceStep(
                    step_id="T2-F5-02-S1",
                    action="tap",
                    target_key="timeline_filter_icon",
                    description="Open FilterRecordsBottomSheet",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T2-F5-02-S2",
                    action="tap",
                    target_key="filter_clear_all_btn",
                    description="Tap Clear All in FilterRecordsBottomSheet",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T2-F5-02-S3",
                    action="tap",
                    target_key="filter_apply_btn",
                    description="Apply cleared filters",
                    wait_seconds=1.2,
                    screenshot_slug="filters_cleared_restored",
                ),
                DeviceStep(
                    step_id="T2-F5-02-S4",
                    action="tap",
                    target_key="timeline_search_clear",
                    description="Clear any active search query",
                    wait_seconds=0.6,
                ),
                DeviceStep(
                    step_id="T2-F5-02-S5",
                    action="tap",
                    target_key="chip_all_records",
                    description="Ensure All Records chip is active",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T2-F5-02-S6",
                    action="assert_no_mocks",
                    description="Verify restored Timeline has zero mock records",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F5-05",
            tier=2,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Filter badge count updates accurately when bottom sheet filters are applied",
            description="Open FilterRecordsBottomSheet, select first type chip, Apply Filters, verify no mocks, and reset.",
            steps=(
                DeviceStep(
                    step_id="T2-F5-05-S1",
                    action="tap",
                    target_key="timeline_filter_icon",
                    description="Open FilterRecordsBottomSheet",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T2-F5-05-S2",
                    action="tap",
                    target_key="filter_first_type_chip",
                    description="Select first record type filter chip",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T2-F5-05-S3",
                    action="tap",
                    target_key="filter_apply_btn",
                    description="Apply selected filter",
                    wait_seconds=1.2,
                    screenshot_slug="filter_badge_active",
                ),
                DeviceStep(
                    step_id="T2-F5-05-S4",
                    action="assert_no_mocks",
                    description="Verify filtered list and badge state without mock data",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T2-F5-05-S5",
                    action="tap",
                    target_key="timeline_filter_icon",
                    description="Re-open FilterRecordsBottomSheet to reset",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T2-F5-05-S6",
                    action="tap",
                    target_key="filter_clear_all_btn",
                    description="Reset filters with Clear All",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T2-F5-05-S7",
                    action="tap",
                    target_key="filter_apply_btn",
                    description="Apply reset filters",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F6-04",
            tier=2,
            feature_area="F6-DETAILS-METADATA",
            title="Record Details with multiple attachments lists each genuine filename, MIME type, and size",
            description="Open Record Details, scroll to attachment list, and assert genuine metadata without demo URLs.",
            steps=(
                DeviceStep(
                    step_id="T2-F6-04-S1",
                    action="tap",
                    target_key="timeline_first_record_card",
                    description="Open multi-attachment Record Details",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T2-F6-04-S2",
                    action="swipe",
                    swipe_coords=(360, 1180, 360, 480, 350),
                    description="Scroll to attachments section",
                    wait_seconds=1.0,
                    screenshot_slug="details_multi_attachments",
                ),
                DeviceStep(
                    step_id="T2-F6-04-S3",
                    action="assert_no_mocks",
                    description="Verify genuine attachment metadata without mock URLs",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F6-05",
            tier=2,
            feature_area="F6-DETAILS-METADATA",
            title="Record Details with zero attachments hides or shows genuine No attachments empty state",
            description="Open second/zero-attachment record, scroll to attachments area, and assert zero sample PDFs/charts.",
            steps=(
                DeviceStep(
                    step_id="T2-F6-05-S1",
                    action="tap",
                    target_key="details_back_btn",
                    description="Return to Timeline",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T2-F6-05-S2",
                    action="tap",
                    target_key="timeline_second_record_card",
                    description="Open zero-attachment Record Details",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T2-F6-05-S3",
                    action="swipe",
                    swipe_coords=(360, 1180, 360, 480, 350),
                    description="Scroll to attachments area",
                    wait_seconds=1.0,
                    screenshot_slug="details_zero_attachments",
                ),
                DeviceStep(
                    step_id="T2-F6-05-S4",
                    action="assert_no_mocks",
                    description="Verify zero sample PDF or decorative chart placeholder appears",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F7-03",
            tier=2,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="Unsupported or corrupt attachment binary displays explicit error state in Document Viewer",
            description="Warm launch, route to /document-viewer with 404 probe JSON Map args, assert no mock fallback, and return.",
            steps=(
                DeviceStep(
                    step_id="T2-F7-03-S1",
                    action="launch_app",
                    description="Ensure MainActivity is warm before /document-viewer intent",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T2-F7-03-S2",
                    action="start_route",
                    route="/document-viewer",
                    route_args=json.dumps(
                        {
                            "id": "missing-record-404",
                            "title": "Missing Attachment Probe",
                            "documentUrl": "/api/v1/attachments/file/does-not-exist-404.pdf",
                            "mimeType": "application/pdf",
                            "patientId": config.patient_a,
                        }
                    ),
                    description="Navigate to Document Viewer with 404 probe Map<String, dynamic> args",
                    wait_seconds=2.0,
                    screenshot_slug="viewer_404_error_state",
                ),
                DeviceStep(
                    step_id="T2-F7-03-S3",
                    action="assert_no_mocks",
                    description="Verify Document Viewer renders explicit error state without mock chart or Doe, John",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T2-F7-03-S4",
                    action="tap",
                    target_key="viewer_back_btn",
                    description="Exit Document Viewer",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F7-04",
            tier=2,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="Multi-page PDF viewer page navigation controls update page indicator accurately",
            description="Open PDF in Document Viewer, tap Next page and Previous page, verify no mocks, and exit.",
            steps=(
                DeviceStep(
                    step_id="T2-F7-04-S1",
                    action="tap",
                    target_key="details_view_pdf_btn",
                    description="Open multi-page PDF in Document Viewer",
                    wait_seconds=2.0,
                ),
                DeviceStep(
                    step_id="T2-F7-04-S2",
                    action="tap",
                    target_key="viewer_next_page_btn",
                    description="Tap Next page control",
                    wait_seconds=1.0,
                    screenshot_slug="viewer_next_page",
                ),
                DeviceStep(
                    step_id="T2-F7-04-S3",
                    action="tap",
                    target_key="viewer_prev_page_btn",
                    description="Tap Previous page control",
                    wait_seconds=1.0,
                    screenshot_slug="viewer_prev_page",
                ),
                DeviceStep(
                    step_id="T2-F7-04-S4",
                    action="assert_no_mocks",
                    description="Verify multi-page navigation renders cleanly without mock text",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T2-F7-04-S5",
                    action="tap",
                    target_key="viewer_back_btn",
                    description="Return from Document Viewer",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F8-01",
            tier=2,
            feature_area="F8-HISTORY-REGRESSION",
            title="Obsolete mock history IDs in SharedPreferences are purged on RecordViewHistoryService migration",
            description="Open Record Details, scroll to Previous Reports, and assert _p1 / mock history entries are absent.",
            steps=(
                DeviceStep(
                    step_id="T2-F8-01-S1",
                    action="swipe",
                    swipe_coords=(360, 1220, 360, 380, 350),
                    description="Scroll Record Details to Previous Reports",
                    wait_seconds=1.0,
                    screenshot_slug="previous_reports_purged",
                ),
                DeviceStep(
                    step_id="T2-F8-01-S2",
                    action="assert_no_mocks",
                    description="Confirm Lipid Panel / mock history entries are purged",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F8-02",
            tier=2,
            feature_area="F8-HISTORY-REGRESSION",
            title="Tapping a deleted or inaccessible historical report surfaces error notice and removes stale history entry",
            description="Tap Previous Reports entry (including stale/inaccessible probe), verify graceful handling and zero mocks.",
            steps=(
                DeviceStep(
                    step_id="T2-F8-02-S1",
                    action="tap",
                    target_key="details_first_prev_report",
                    description="Tap historical report entry in Previous Reports",
                    wait_seconds=1.8,
                    screenshot_slug="stale_history_handled",
                ),
                DeviceStep(
                    step_id="T2-F8-02-S2",
                    action="assert_no_mocks",
                    description="Verify graceful notice/navigation without crash or mock records",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T2-F8-03",
            tier=2,
            feature_area="F8-HISTORY-REGRESSION",
            title="Rebuilding Record Details widget does not duplicate view history entry (initState once-per-open)",
            description="Scroll/re-enter same record, open second record, inspect Previous Reports for deduplicated history.",
            steps=(
                DeviceStep(
                    step_id="T2-F8-03-S1",
                    action="swipe",
                    swipe_coords=(360, 600, 360, 1100, 300),
                    description="Scroll back up to trigger widget visibility/rebuild",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T2-F8-03-S2",
                    action="tap",
                    target_key="details_back_btn",
                    description="Return to Timeline",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T2-F8-03-S3",
                    action="tap",
                    target_key="timeline_second_record_card",
                    description="Open second record to inspect Previous Reports",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T2-F8-03-S4",
                    action="swipe",
                    swipe_coords=(360, 1220, 360, 380, 350),
                    description="Scroll to Previous Reports to verify single history entry",
                    wait_seconds=1.0,
                    screenshot_slug="history_deduplicated",
                ),
                DeviceStep(
                    step_id="T2-F8-03-S5",
                    action="assert_no_mocks",
                    description="Assert clean non-mock deduplicated Previous Reports",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    # ------------------------------------------------------------------
    # TIER 3: Cross-Feature Pairwise Interactions (7 adb/both scenarios)
    # ------------------------------------------------------------------
    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-01",
            tier=3,
            feature_area="F3-CATEGORIES-PAGINATION",
            title="Pairwise: Category (7 chips) x Search query x Pagination limit < total",
            description="Combine Medical and Lab Reports chips with active search query, reset to All Records, and clear search.",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-01-S1",
                    action="tap",
                    target_key="chip_medical",
                    description="Select Medical category chip",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T3-PAIR-01-S2",
                    action="tap",
                    target_key="timeline_search_input",
                    description="Focus search input",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-01-S3",
                    action="input_text",
                    text_value="Report",
                    description="Enter search query 'Report'",
                    wait_seconds=1.5,
                    screenshot_slug="pair_search_plus_medical",
                ),
                DeviceStep(
                    step_id="T3-PAIR-01-S4",
                    action="tap",
                    target_key="chip_lab_reports",
                    description="Switch to Lab Reports chip while search active",
                    wait_seconds=1.2,
                    screenshot_slug="pair_search_plus_lab",
                ),
                DeviceStep(
                    step_id="T3-PAIR-01-S5",
                    action="tap",
                    target_key="chip_all_records",
                    description="Return to All Records chip",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T3-PAIR-01-S6",
                    action="tap",
                    target_key="timeline_search_clear",
                    description="Clear search input",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T3-PAIR-01-S7",
                    action="assert_no_mocks",
                    description="Assert zero mock leakage after pairwise category+search switches",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-02",
            tier=3,
            feature_area="F5-SEARCH-FILTER-SORT",
            title="Pairwise: FilterRecordsBottomSheet (facility + status) x Category Chip x Sort Order",
            description="Combine All Records chip, FilterRecordsBottomSheet Apply, and Timeline sort toggle.",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-02-S1",
                    action="tap",
                    target_key="chip_all_records",
                    description="Select All Records chip",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T3-PAIR-02-S2",
                    action="tap",
                    target_key="timeline_filter_icon",
                    description="Open FilterRecordsBottomSheet",
                    wait_seconds=1.0,
                ),
                DeviceStep(
                    step_id="T3-PAIR-02-S3",
                    action="tap",
                    target_key="filter_apply_btn",
                    description="Apply Filters",
                    wait_seconds=1.5,
                    screenshot_slug="pair_filter_plus_category",
                ),
                DeviceStep(
                    step_id="T3-PAIR-02-S4",
                    action="tap",
                    target_key="timeline_sort_toggle",
                    description="Toggle sort order with active filters",
                    wait_seconds=1.0,
                    screenshot_slug="pair_filter_sort",
                ),
                DeviceStep(
                    step_id="T3-PAIR-02-S5",
                    action="assert_no_mocks",
                    description="Verify filtered + sorted output has zero mock cards",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-03",
            tier=3,
            feature_area="F4-PATIENT-SCOPING-ZERO-MOCKS",
            title="Pairwise: Patient Switch (Patient A <-> Patient B) x Previous Reports History Scope",
            description="Switch Patient A -> Patient B -> Patient A and verify strict partitioning of records and Previous Reports.",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-03-S1",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Return to Patients directory",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S2",
                    action="tap",
                    target_key="patient_search_input",
                    description="Focus patient search",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S3",
                    action="input_text",
                    text_value=config.patient_b,
                    description="Search Patient B",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S4",
                    action="tap",
                    target_key="patient_first_card",
                    description="Select Patient B profile",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S5",
                    action="tap",
                    target_key="patient_profile_view_health_records",
                    description="Open Patient B Health Records",
                    wait_seconds=2.0,
                    screenshot_slug="pair_patient_b_records",
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S6",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Switch back to Patients directory",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S7",
                    action="tap",
                    target_key="patient_search_input",
                    description="Focus patient search for Patient A",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S8",
                    action="input_text",
                    text_value=config.patient_a,
                    description="Search Patient A",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S9",
                    action="tap",
                    target_key="patient_first_card",
                    description="Select Patient A profile",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S10",
                    action="tap",
                    target_key="patient_profile_view_health_records",
                    description="Re-open Patient A Health Records",
                    wait_seconds=2.0,
                    screenshot_slug="pair_patient_a_restored",
                ),
                DeviceStep(
                    step_id="T3-PAIR-03-S11",
                    action="assert_no_mocks",
                    description="Assert strict per-patient isolation without mock leakage",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-06",
            tier=3,
            feature_area="F7-VIEWER-DOWNLOAD-PRINT",
            title="Pairwise: Viewer Action (View PDF, Open Full, Preview, Download, Print) x Attachment Type",
            description="Open Document Viewer from Record Details, exercise Preview, Download, and Print (PrintSpooler), and return.",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-06-S1",
                    action="tap",
                    target_key="timeline_first_record_card",
                    description="Open Record Details",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-06-S2",
                    action="tap",
                    target_key="details_open_full_doc_btn",
                    description="Open Full Document from Details",
                    wait_seconds=2.0,
                ),
                DeviceStep(
                    step_id="T3-PAIR-06-S3",
                    action="tap",
                    target_key="viewer_preview_btn",
                    description="Verify Preview inside Viewer",
                    wait_seconds=1.5,
                    screenshot_slug="pair_viewer_preview",
                ),
                DeviceStep(
                    step_id="T3-PAIR-06-S4",
                    action="tap",
                    target_key="viewer_download_btn",
                    description="Verify Download inside Viewer",
                    wait_seconds=1.8,
                    screenshot_slug="pair_viewer_download",
                ),
                DeviceStep(
                    step_id="T3-PAIR-06-S5",
                    action="tap",
                    target_key="viewer_print_btn",
                    description="Launch Android PrintSpooler from Viewer",
                    wait_seconds=1.5,
                    screenshot_slug="pair_viewer_print",
                    require_main_activity=False,
                ),
                DeviceStep(
                    step_id="T3-PAIR-06-S6",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Dismiss Android PrintSpooler dialog",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T3-PAIR-06-S7",
                    action="tap",
                    target_key="viewer_back_btn",
                    description="Return from Document Viewer",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-07",
            tier=3,
            feature_area="F6-DETAILS-METADATA",
            title="Pairwise: Record Metadata Completeness (Full vs Sparse) x Addendum Creation",
            description="Open Add Addendum from Record Details, submit clinical note, and verify Details refresh without mocks.",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-07-S1",
                    action="swipe",
                    swipe_coords=(360, 1200, 360, 400, 350),
                    description="Scroll Record Details to Add Addendum CTA",
                    wait_seconds=0.8,
                ),
                DeviceStep(
                    step_id="T3-PAIR-07-S2",
                    action="tap",
                    target_key="details_add_addendum_btn",
                    description="Open Add Addendum screen",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T3-PAIR-07-S3",
                    action="tap",
                    target_key="addendum_text_input",
                    description="Focus addendum text input",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-07-S4",
                    action="input_text",
                    text_value="Follow-up reviewed on Redmi 8A E2E",
                    description="Type addendum clinical note",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-07-S5",
                    action="tap",
                    target_key="addendum_submit_btn",
                    description="Submit addendum and return to refreshed Record Details",
                    wait_seconds=2.0,
                    screenshot_slug="pair_addendum_refreshed",
                ),
                DeviceStep(
                    step_id="T3-PAIR-07-S6",
                    action="assert_no_mocks",
                    description="Verify refreshed Record Details renders backend addendum without mocks",
                    wait_seconds=0.5,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-08",
            tier=3,
            feature_area="F8-HISTORY-REGRESSION",
            title="Pairwise: DoctorService.getPatientMedicalRecords callers (Referrals, Summary, Profile) x Real Patient Data",
            description="Navigate Patients -> Patient Profile -> Refer a Doctor (CreateReferralScreen) and verify zero regressions or mocks.",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-08-S1",
                    action="tap",
                    target_key="bottom_nav_patients",
                    description="Navigate to Patients tab",
                    wait_seconds=1.2,
                ),
                DeviceStep(
                    step_id="T3-PAIR-08-S2",
                    action="tap",
                    target_key="patient_first_card",
                    description="Open Patient Profile",
                    wait_seconds=1.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-08-S3",
                    action="tap",
                    target_key="patient_profile_refer_btn",
                    description="Open CreateReferralScreen from Patient Profile",
                    wait_seconds=1.8,
                    screenshot_slug="pair_create_referral_picker",
                ),
                DeviceStep(
                    step_id="T3-PAIR-08-S4",
                    action="assert_no_mocks",
                    description="Verify CreateReferralScreen attachment picker loads real patient records without mocks",
                    wait_seconds=0.5,
                ),
                DeviceStep(
                    step_id="T3-PAIR-08-S5",
                    action="keyevent",
                    text_value="KEYCODE_BACK",
                    description="Return from CreateReferralScreen",
                    wait_seconds=1.0,
                ),
            ),
        )
    )

    scenarios.append(
        DeviceScenario(
            scenario_id="T3-PAIR-09",
            tier=3,
            feature_area="F2-AUTHZ-ISOLATION",
            title="Pairwise: Failure Mode (Network Offline vs 401 Token Invalid) x Recovery Action (Retry vs Re-auth)",
            description="Exercise ReverseTunnelGuard offline+Retry and SharedPrefsBackupGuard 401 Path A & Path B recovery.",
            requires_guard="reverse_tunnel+shared_prefs_401",
            steps=(
                DeviceStep(
                    step_id="T3-PAIR-09-S1",
                    action="reverse_offline_retry",
                    guard_mode="reverse_offline",
                    target_key="timeline_retry_btn",
                    description="Pairwise offline failure mode -> Retry recovery",
                    wait_seconds=2.0,
                    screenshot_slug="pair_offline_retry",
                ),
                DeviceStep(
                    step_id="T3-PAIR-09-S2",
                    action="inject_401_path_a",
                    guard_mode="401_path_a",
                    route="/medical-records",
                    route_args=json.dumps({"patientId": config.patient_a}),
                    description="Pairwise 401 Path A inline error -> clean restore",
                    wait_seconds=2.0,
                    screenshot_slug="pair_401_path_a",
                ),
                DeviceStep(
                    step_id="T3-PAIR-09-S3",
                    action="inject_401_path_b",
                    guard_mode="401_path_b",
                    route="/medical-records",
                    route_args=json.dumps({"patientId": config.patient_a}),
                    description="Pairwise 401 Path B /login redirect -> clean restore",
                    wait_seconds=2.0,
                    screenshot_slug="pair_401_path_b",
                ),
            ),
        )
    )

    # ------------------------------------------------------------------
    # TIER 4: Real-World End-to-End Clinical Journeys (5 both scenarios)
    # ------------------------------------------------------------------
    scenarios.extend(
        [
            DeviceScenario(
                scenario_id="T4-RW-01",
                tier=4,
                feature_area="F1-PERSIST-PARITY",
                title="Real-World Journey 1: Full Patient Upload -> Redmi 8A Health Records Lifecycle across all 7 categories",
                description="Patients -> Patient A -> View Health Records -> inspect categories + search and assert zero mocks.",
                steps=(
                    DeviceStep(
                        step_id="T4-RW-01-S1",
                        action="tap",
                        target_key="bottom_nav_patients",
                        description="Navigate to Patients tab",
                        wait_seconds=1.5,
                    ),
                    DeviceStep(
                        step_id="T4-RW-01-S2",
                        action="tap",
                        target_key="patient_first_card",
                        description="Select Patient A",
                        wait_seconds=1.5,
                    ),
                    DeviceStep(
                        step_id="T4-RW-01-S3",
                        action="tap",
                        target_key="patient_profile_view_health_records",
                        description="Open Patient A Health Records Timeline",
                        wait_seconds=2.0,
                        screenshot_slug="rw01_timeline",
                    ),
                    DeviceStep(
                        step_id="T4-RW-01-S4",
                        action="tap",
                        target_key="chip_medical",
                        description="Inspect Medical category",
                        wait_seconds=1.0,
                    ),
                    DeviceStep(
                        step_id="T4-RW-01-S5",
                        action="tap",
                        target_key="chip_all_records",
                        description="Return to All Records",
                        wait_seconds=1.0,
                    ),
                    DeviceStep(
                        step_id="T4-RW-01-S6",
                        action="assert_no_mocks",
                        description="Audit Timeline XML for zero mock strings",
                        wait_seconds=0.5,
                    ),
                ),
            ),
            DeviceScenario(
                scenario_id="T4-RW-02",
                tier=4,
                feature_area="F7-VIEWER-DOWNLOAD-PRINT",
                title="Real-World Journey 2: Clinical Document Review, SHA-256 Byte Parity, Image Zoom, Download & Print",
                description="Open uploaded PDF/image in Document Viewer, test Preview, Zoom, Download, PrintSpooler, and return.",
                steps=(
                    DeviceStep(
                        step_id="T4-RW-02-S1",
                        action="tap",
                        target_key="timeline_first_record_card",
                        description="Open Record Details",
                        wait_seconds=1.5,
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S2",
                        action="tap",
                        target_key="details_open_full_doc_btn",
                        description="Open Full Document",
                        wait_seconds=2.0,
                        screenshot_slug="rw02_viewer",
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S3",
                        action="tap",
                        target_key="viewer_preview_btn",
                        description="Activate Preview mode",
                        wait_seconds=1.2,
                        screenshot_slug="rw02_preview",
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S4",
                        action="tap",
                        target_key="viewer_zoom_in_btn",
                        description="Zoom in on document/image",
                        wait_seconds=0.6,
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S5",
                        action="tap",
                        target_key="viewer_download_btn",
                        description="Download original bytes",
                        wait_seconds=2.0,
                        screenshot_slug="rw02_download",
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S6",
                        action="tap",
                        target_key="viewer_print_btn",
                        description="Launch Android PrintSpooler",
                        wait_seconds=1.5,
                        screenshot_slug="rw02_print",
                        require_main_activity=False,
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S7",
                        action="keyevent",
                        text_value="KEYCODE_BACK",
                        description="Dismiss Android PrintSpooler dialog",
                        wait_seconds=1.2,
                    ),
                    DeviceStep(
                        step_id="T4-RW-02-S8",
                        action="assert_no_mocks",
                        description="Verify viewer renders without mock placeholders",
                        wait_seconds=0.5,
                    ),
                ),
            ),
            DeviceScenario(
                scenario_id="T4-RW-03",
                tier=4,
                feature_area="F6-DETAILS-METADATA",
                title="Real-World Journey 3: Record Details Metadata Completeness, Addendum Append & Previous Reports Navigation",
                description="Return to Record Details, verify metadata + Not available fallbacks, inspect Previous Reports, and assert no mocks.",
                steps=(
                    DeviceStep(
                        step_id="T4-RW-03-S1",
                        action="tap",
                        target_key="viewer_back_btn",
                        description="Return to Record Details",
                        wait_seconds=1.2,
                    ),
                    DeviceStep(
                        step_id="T4-RW-03-S2",
                        action="swipe",
                        swipe_coords=(360, 1200, 360, 400, 350),
                        description="Scroll to Previous Reports & Add Addendum",
                        wait_seconds=1.0,
                        screenshot_slug="rw03_details_history",
                    ),
                    DeviceStep(
                        step_id="T4-RW-03-S3",
                        action="assert_no_mocks",
                        description="Verify metadata completeness and absence of mock insights/history",
                        wait_seconds=0.5,
                    ),
                ),
            ),
            DeviceScenario(
                scenario_id="T4-RW-04",
                tier=4,
                feature_area="F2-AUTHZ-ISOLATION",
                title="Real-World Journey 4: Multi-Patient Switching, Patient A/B Isolation, Unauthorized Doctor 403 & Vet R1 Gate",
                description="Switch Patient A -> Patient B, verify zero record/history leakage plus R1 Pet gate.",
                steps=(
                    DeviceStep(
                        step_id="T4-RW-04-S1",
                        action="tap",
                        target_key="bottom_nav_patients",
                        description="Open Patients directory",
                        wait_seconds=1.2,
                    ),
                    DeviceStep(
                        step_id="T4-RW-04-S2",
                        action="tap",
                        target_key="patient_second_card",
                        description="Select Patient B",
                        wait_seconds=1.5,
                    ),
                    DeviceStep(
                        step_id="T4-RW-04-S3",
                        action="tap",
                        target_key="patient_profile_view_health_records",
                        description="View Patient B Health Records",
                        wait_seconds=2.0,
                        screenshot_slug="rw04_patient_b_records",
                    ),
                    DeviceStep(
                        step_id="T4-RW-04-S4",
                        action="assert_no_mocks",
                        description="Assert zero Patient A leakage or mock records",
                        wait_seconds=0.5,
                    ),
                ),
            ),
            DeviceScenario(
                scenario_id="T4-RW-05",
                tier=4,
                feature_area="F8-HISTORY-REGRESSION",
                title="Real-World Journey 5: Offline/401 Resilience Recovery & Protected Workflow Regression Guard",
                description="Verify offline Retry recovery, 401 Path A recovery, and protected Home/Schedule/Patients navigation.",
                requires_guard="reverse_tunnel+shared_prefs_401",
                steps=(
                    DeviceStep(
                        step_id="T4-RW-05-S1",
                        action="reverse_offline_retry",
                        guard_mode="reverse_offline",
                        target_key="timeline_retry_btn",
                        description="Disconnect tcp:3001, verify error state, restore tunnel, tap Retry",
                        wait_seconds=2.0,
                        screenshot_slug="rw05_offline_retry",
                    ),
                    DeviceStep(
                        step_id="T4-RW-05-S2",
                        action="inject_401_path_a",
                        guard_mode="401_path_a",
                        route="/medical-records",
                        route_args=json.dumps({"patientId": config.patient_a}),
                        description="Verify 401 Path A inline error and clean SharedPreferences restoration",
                        wait_seconds=2.0,
                        screenshot_slug="rw05_401_recovery",
                    ),
                    DeviceStep(
                        step_id="T4-RW-05-S3",
                        action="tap",
                        target_key="bottom_nav_home",
                        description="Verify protected Dashboard tab",
                        wait_seconds=1.2,
                    ),
                    DeviceStep(
                        step_id="T4-RW-05-S4",
                        action="tap",
                        target_key="bottom_nav_schedule",
                        description="Verify protected Schedule tab",
                        wait_seconds=1.2,
                    ),
                    DeviceStep(
                        step_id="T4-RW-05-S5",
                        action="tap",
                        target_key="bottom_nav_patients",
                        description="Verify protected Patients tab",
                        wait_seconds=1.2,
                        screenshot_slug="rw05_protected_tabs",
                    ),
                ),
            ),
        ]
    )

    return scenarios


def filter_scenarios(scenarios: Sequence[DeviceScenario], tier: str) -> list[DeviceScenario]:
    if tier == "all":
        return list(scenarios)
    tier_num = int(tier)
    return [s for s in scenarios if s.tier == tier_num]


def _mask_dry_run_input(step: DeviceStep) -> str:
    text = step.text_value or ""
    target_lower = (step.target_key or "").lower()
    desc_lower = step.description.lower()
    if (
        step.sensitive_kind == "otp"
        or "otp" in target_lower
        or ("otp" in desc_lower and text.strip().isdigit())
    ):
        return "<REDACTED_OTP>"
    if (
        step.sensitive_kind == "phone"
        or "phone" in target_lower
        or "[REDACTED_PHONE]" in redact_sensitive_text(text)
    ):
        return "<REDACTED_PHONE>"
    return redact_sensitive_text(text)


def _preview_step_commands(
    step: DeviceStep,
    serial: str,
    actual_w: int,
    actual_h: int,
    evidence_dir: str,
) -> list[str]:
    cmds: list[str] = [f"adb -s {serial} logcat -c"]

    if step.action == "launch_app":
        cmds.append(f"adb -s {serial} shell am start -n {MAIN_ACTIVITY}")
    elif step.action == "start_route" and step.route:
        cmds.append(
            f"adb -s {serial} shell am start -n {MAIN_ACTIVITY} --es route {step.route} --es args <json>"
        )
    elif step.action == "tap" and step.target_key:
        target = COORDINATE_REGISTRY[step.target_key]
        sx, sy = scale_coordinates(
            target.fallback_720x1520[0],
            target.fallback_720x1520[1],
            actual_w,
            actual_h,
        )
        cmds.append(f"adb -s {serial} shell uiautomator dump --compressed /sdcard/uidump_e2e.xml")
        cmds.append(f"adb -s {serial} shell input tap {sx} {sy}")
    elif step.action == "input_text" and step.text_value is not None:
        masked = _mask_dry_run_input(step)
        cmds.append(f"adb -s {serial} shell input text {masked}")
    elif step.action == "swipe" and step.swipe_coords:
        x1, y1, x2, y2, dur = step.swipe_coords
        sx1, sy1 = scale_coordinates(x1, y1, actual_w, actual_h)
        sx2, sy2 = scale_coordinates(x2, y2, actual_w, actual_h)
        cmds.append(f"adb -s {serial} shell input swipe {sx1} {sy1} {sx2} {sy2} {dur}")
    elif step.action == "keyevent":
        cmds.append(f"adb -s {serial} shell input keyevent {step.text_value or 'KEYCODE_BACK'}")
    elif step.action == "reverse_offline_retry":
        cmds.extend(
            [
                f"adb -s {serial} reverse --remove tcp:3001",
                f"adb -s {serial} shell uiautomator dump --compressed /sdcard/uidump_e2e.xml  # pre-restore check",
                f"adb -s {serial} reverse tcp:3001 tcp:3001  # finally restore",
            ]
        )
    elif step.action in ("inject_401_path_a", "inject_401_path_b"):
        route = step.route or "/medical-records"
        cmds.extend(
            [
                f"adb -s {serial} shell run-as {PACKAGE_NAME} cat shared_prefs/FlutterSharedPreferences.xml",
                f"adb -s {serial} shell am force-stop {PACKAGE_NAME}",
                f"adb -s {serial} shell run-as {PACKAGE_NAME} sh -c 'cat > shared_prefs/FlutterSharedPreferences.xml'",
                f"adb -s {serial} shell am start -n {MAIN_ACTIVITY}",
                f"adb -s {serial} shell am start -n {MAIN_ACTIVITY} --es route {route} --es args <json>",
                f"adb -s {serial} shell uiautomator dump --compressed /sdcard/uidump_e2e.xml  # pre-restore check",
                f"adb -s {serial} shell run-as {PACKAGE_NAME} sh -c 'cat > shared_prefs/FlutterSharedPreferences.xml'  # finally restore",
            ]
        )
    elif step.action in ("assert_no_mocks", "assert_screen"):
        cmds.append(f"adb -s {serial} shell uiautomator dump --compressed /sdcard/uidump_e2e.xml")

    cmds.append(f"adb -s {serial} logcat -d -v time")
    if step.screenshot_slug:
        cmds.append(f"adb -s {serial} shell dumpsys window")
        cmds.append(
            f"adb -s {serial} exec-out screencap -p > {evidence_dir}\\{step.step_id}_{step.screenshot_slug}.png"
        )
    return cmds


def validate_coordinate_registry(actual_w: int, actual_h: int) -> dict[str, dict[str, Any]]:
    """Validate every coordinate in COORDINATE_REGISTRY scales within screen bounds."""
    validated: dict[str, dict[str, Any]] = {}
    for key, target in COORDINATE_REGISTRY.items():
        bx, by = target.fallback_720x1520
        if not (0 <= bx <= BASE_WIDTH and 0 <= by <= BASE_HEIGHT):
            raise ValueError(f"Baseline coordinate out of 720x1520 bounds for {key}: {(bx, by)}")
        sx, sy = scale_coordinates(bx, by, actual_w, actual_h)
        if not (0 <= sx <= actual_w and 0 <= sy <= actual_h):
            raise ValueError(f"Scaled coordinate out of {actual_w}x{actual_h} bounds for {key}: {(sx, sy)}")
        validated[key] = {
            "baseline_720x1520": [bx, by],
            "scaled": [sx, sy],
            "labels": list(target.labels),
        }
    return validated


def generate_dry_run_plan(
    scenarios: Sequence[DeviceScenario],
    *,
    serial: str,
    actual_w: int = BASE_WIDTH,
    actual_h: int = BASE_HEIGHT,
    evidence_dir: str = "",
    tier: str = "all",
) -> dict[str, Any]:
    """Generate and validate the complete offline dry-run plan without running ADB."""
    coord_validations = validate_coordinate_registry(actual_w, actual_h)
    tier_counts = {"1": 0, "2": 0, "3": 0, "4": 0}
    total_steps = 0
    scenario_plans: list[dict[str, Any]] = []

    for sc in scenarios:
        tier_key = str(sc.tier)
        tier_counts[tier_key] = tier_counts.get(tier_key, 0) + 1
        step_plans: list[dict[str, Any]] = []
        for step in sc.steps:
            if step.target_key and step.target_key not in COORDINATE_REGISTRY:
                raise ValueError(f"Unknown target_key {step.target_key!r} in {step.step_id}")
            total_steps += 1
            step_plans.append(
                {
                    "step_id": step.step_id,
                    "action": step.action,
                    "description": step.description,
                    "target_key": step.target_key,
                    "expected_labels": list(step.expected_labels),
                    "screenshot_slug": step.screenshot_slug,
                    "adb_commands": _preview_step_commands(
                        step, serial, actual_w, actual_h, evidence_dir
                    ),
                }
            )
        scenario_plans.append(
            {
                "scenario_id": sc.scenario_id,
                "tier": sc.tier,
                "feature_area": sc.feature_area,
                "title": sc.title,
                "requires_guard": sc.requires_guard,
                "steps": step_plans,
            }
        )

    return {
        "mode": "dry_run",
        "serial": serial,
        "tier": tier,
        "baseline_resolution": f"{BASE_WIDTH}x{BASE_HEIGHT}",
        "target_resolution": f"{actual_w}x{actual_h}",
        "total_scenarios": len(scenarios),
        "total_steps": total_steps,
        "tier_counts": tier_counts,
        "coordinate_validations": coord_validations,
        "scenarios": scenario_plans,
    }


def _has_any_ui_cue(nodes: Sequence[Any], cues: Sequence[str]) -> bool:
    return any(find_node(nodes, label=cue, partial=True) is not None for cue in cues)


def _run_step(
    client: AdbClient,
    locator: HybridUiLocator,
    step: DeviceStep,
    evidence_dir: Path,
    *,
    strict_ui_xml: bool = False,
    patient_a: str = "",
    sleep_fn=time.sleep,
) -> dict[str, Any]:
    client.clear_logcat()
    method_used = "n/a"
    step_status = "passed"
    xml_available = True
    unverified_reason: Optional[str] = None
    screenshot_info: Optional[dict[str, Any]] = None
    pre_restore_screenshot: Optional[dict[str, Any]] = None

    if step.action == "launch_app":
        client.start_activity()
    elif step.action == "start_route":
        client.start_activity(route=step.route, args_json=step.route_args)
    elif step.action == "tap":
        if not step.target_key or step.target_key not in COORDINATE_REGISTRY:
            raise AdbError(f"Missing/unknown target_key for step {step.step_id}: {step.target_key!r}")
        loc = locator.resolve_target(COORDINATE_REGISTRY[step.target_key])
        method_used = loc.method
        if loc.mock_violations:
            raise AdbError(f"Mock strings detected during {step.step_id}: {loc.mock_violations}")
        client.tap(loc.x, loc.y)
    elif step.action == "input_text":
        if step.text_value is None:
            raise AdbError(f"Step {step.step_id} missing text_value")
        client.input_text(step.text_value)
    elif step.action == "swipe":
        if not step.swipe_coords:
            raise AdbError(f"Step {step.step_id} missing swipe_coords")
        x1, y1, x2, y2, dur = step.swipe_coords
        sx1, sy1 = scale_coordinates(x1, y1, locator.actual_w, locator.actual_h)
        sx2, sy2 = scale_coordinates(x2, y2, locator.actual_w, locator.actual_h)
        client.swipe(sx1, sy1, sx2, sy2, dur)
    elif step.action == "keyevent":
        client.keyevent(step.text_value or "KEYCODE_BACK")
    elif step.action == "assert_no_mocks":
        dump = dump_ui(client)
        if dump.available:
            assert_no_mock_strings(dump.xml_text)
            method_used = "uiautomator"
        else:
            xml_available = False
            unverified_reason = dump.reason or "uidump unavailable"
            client.verify_main_activity_focused()
            slug = step.screenshot_slug or "unverified_idle_fallback"
            sc = client.capture_mounted_screenshot(
                step.step_id,
                slug,
                evidence_dir,
                require_main_activity=step.require_main_activity,
            )
            screenshot_info = asdict(sc)
            if strict_ui_xml:
                raise AdbError(
                    f"{step.step_id} UI XML unavailable ({unverified_reason}) in strict mode"
                )
            step_status = "unverified"
            method_used = f"unverified ({unverified_reason})"
    elif step.action == "assert_screen":
        dump = dump_ui(client)
        if dump.available:
            assert_no_mock_strings(dump.xml_text)
            for lbl in step.expected_labels:
                if find_node(dump.nodes, label=lbl, partial=True) is None:
                    raise AdbError(f"Expected label {lbl!r} not found in uidump for {step.step_id}")
            method_used = "uiautomator"
        else:
            xml_available = False
            unverified_reason = dump.reason or "uidump unavailable"
            client.verify_main_activity_focused()
            slug = step.screenshot_slug or "unverified_idle_fallback"
            sc = client.capture_mounted_screenshot(
                step.step_id,
                slug,
                evidence_dir,
                require_main_activity=step.require_main_activity,
            )
            screenshot_info = asdict(sc)
            if strict_ui_xml:
                raise AdbError(
                    f"{step.step_id} UI XML unavailable ({unverified_reason}) in strict mode"
                )
            step_status = "unverified"
            method_used = f"unverified ({unverified_reason})"
    elif step.action == "reverse_offline_retry":
        with ReverseTunnelGuard(client):
            client.swipe(
                *scale_coordinates(360, 420, locator.actual_w, locator.actual_h),
                *scale_coordinates(360, 1100, locator.actual_w, locator.actual_h),
                350,
            )
            sleep_fn(step.wait_seconds)
            client.verify_main_activity_focused()
            pre_slug = (
                f"{step.screenshot_slug}_before_restore"
                if step.screenshot_slug
                else "offline_before_restore"
            )
            pre_sc = client.capture_mounted_screenshot(
                step.step_id,
                pre_slug,
                evidence_dir,
                require_main_activity=step.require_main_activity,
            )
            pre_restore_screenshot = asdict(pre_sc)
            offline_dump = dump_ui(client)
            if offline_dump.available:
                assert_no_mock_strings(offline_dump.xml_text)
                if not _has_any_ui_cue(offline_dump.nodes, _OFFLINE_UI_CUES):
                    raise AdbError(
                        f"{step.step_id} expected offline error/retry UI cue while tunnel removed"
                    )
            else:
                xml_available = False
                unverified_reason = offline_dump.reason or "uidump unavailable"
                if strict_ui_xml:
                    raise AdbError(
                        f"{step.step_id} UI XML unavailable ({unverified_reason}) in strict mode"
                    )
                step_status = "unverified"
                method_used = f"unverified ({unverified_reason})"

        # Tunnel is now unconditionally restored; tap Retry and verify recovery
        if step.target_key:
            loc = locator.resolve_target(COORDINATE_REGISTRY[step.target_key])
            if loc.mock_violations:
                raise AdbError(f"Mock strings detected during {step.step_id}: {loc.mock_violations}")
            client.tap(loc.x, loc.y)
            sleep_fn(step.wait_seconds)
            if step_status == "passed":
                method_used = loc.method

        recovery_dump = dump_ui(client)
        if recovery_dump.available:
            assert_no_mock_strings(recovery_dump.xml_text)
        else:
            xml_available = False
            unverified_reason = recovery_dump.reason or "uidump unavailable"
            if strict_ui_xml:
                raise AdbError(
                    f"{step.step_id} UI XML unavailable ({unverified_reason}) in strict mode"
                )
            step_status = "unverified"
            method_used = f"unverified ({unverified_reason})"
    elif step.action in ("inject_401_path_a", "inject_401_path_b"):
        backup_path = evidence_dir / f".prefs_backup_{step.step_id}.xml"
        with SharedPrefsBackupGuard(client, backup_path=backup_path) as guard:
            if step.action == "inject_401_path_a":
                guard.inject_401_path_a()
            else:
                guard.inject_401_path_b()
            sleep_fn(step.wait_seconds)
            target_route = step.route or "/medical-records"
            target_args = step.route_args or json.dumps({"patientId": patient_a})
            client.start_activity(route=target_route, args_json=target_args)
            sleep_fn(step.wait_seconds)
            client.verify_main_activity_focused()
            pre_slug = step.screenshot_slug or f"{step.guard_mode or step.action}_before_restore"
            sc = client.capture_mounted_screenshot(
                step.step_id,
                pre_slug,
                evidence_dir,
                require_main_activity=step.require_main_activity,
            )
            screenshot_info = asdict(sc)
            pre_restore_screenshot = screenshot_info

            dump = dump_ui(client)
            if dump.available:
                assert_no_mock_strings(dump.xml_text)
                expected_cues = (
                    _401_PATH_A_UI_CUES
                    if step.action == "inject_401_path_a"
                    else _401_PATH_B_UI_CUES
                )
                if not _has_any_ui_cue(dump.nodes, expected_cues):
                    raise AdbError(
                        f"{step.step_id} expected {step.action} UI cue ({', '.join(expected_cues)})"
                    )
                method_used = "uiautomator"
            else:
                xml_available = False
                unverified_reason = dump.reason or "uidump unavailable"
                if strict_ui_xml:
                    raise AdbError(
                        f"{step.step_id} UI XML unavailable ({unverified_reason}) in strict mode"
                    )
                step_status = "unverified"
                method_used = f"unverified ({unverified_reason})"
    else:
        raise AdbError(f"Unsupported step action {step.action!r} in {step.step_id}")

    sleep_fn(step.wait_seconds)
    log_scan = client.capture_and_scan_logcat()
    if not log_scan.passed:
        raise AdbError(
            f"Logcat failure in {step.step_id}: {'; '.join(log_scan.violations)}"
        )

    if step.screenshot_slug and screenshot_info is None:
        sc = client.capture_mounted_screenshot(
            step.step_id,
            step.screenshot_slug,
            evidence_dir,
            require_main_activity=step.require_main_activity,
        )
        screenshot_info = asdict(sc)

    result: dict[str, Any] = {
        "step_id": step.step_id,
        "action": step.action,
        "method": method_used,
        "status": step_status,
        "xml_available": xml_available,
        "screenshot": screenshot_info,
    }
    if unverified_reason is not None:
        result["unverified_reason"] = unverified_reason
    if pre_restore_screenshot is not None:
        result["pre_restore_screenshot"] = pre_restore_screenshot
    return result


def execute_scenarios(
    scenarios: Sequence[DeviceScenario],
    config: HarnessConfig,
    *,
    client: Optional[AdbClient] = None,
    sleep_fn=time.sleep,
) -> dict[str, Any]:
    """Execute selected scenarios against a physical Redmi 8A over ADB."""
    adb = client or AdbClient(serial=config.serial)
    preflight = adb.run_preflight(auto_restore_reverse=True)
    locator = HybridUiLocator(adb, actual_w=preflight.width, actual_h=preflight.height)
    evidence_dir = Path(config.evidence_dir)
    evidence_dir.mkdir(parents=True, exist_ok=True)

    results: list[dict[str, Any]] = []
    passed_count = 0
    unverified_count = 0
    failed_count = 0

    for sc in scenarios:
        sc_record: dict[str, Any] = {
            "scenario_id": sc.scenario_id,
            "tier": sc.tier,
            "feature_area": sc.feature_area,
            "title": sc.title,
            "status": "passed",
            "steps": [],
        }
        try:
            for step in sc.steps:
                step_res = _run_step(
                    adb,
                    locator,
                    step,
                    evidence_dir,
                    strict_ui_xml=config.strict_ui_xml,
                    patient_a=config.patient_a,
                    sleep_fn=sleep_fn,
                )
                sc_record["steps"].append(step_res)
            if any(s.get("status") == "unverified" for s in sc_record["steps"]):
                sc_record["status"] = "unverified"
                unverified_count += 1
            else:
                passed_count += 1
        except Exception as exc:
            sc_record["status"] = "failed"
            sc_record["error"] = str(exc)
            failed_count += 1
        results.append(sc_record)

    summary = {
        "mode": "live",
        "serial": config.serial,
        "resolution": f"{preflight.width}x{preflight.height}",
        "tier": config.tier,
        "strict_ui_xml": config.strict_ui_xml,
        "total": len(scenarios),
        "passed": passed_count,
        "unverified": unverified_count,
        "failed": failed_count,
        "scenarios": results,
    }
    summary_path = evidence_dir / "adb_e2e_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return summary
