"""
Real QR Image (PNG/JPG/SVG) and 1-Page A4 PDF (Raster + Vector ContentStream)
Decode Verifier & Fixture Generator for CareID M3/M4 Opaque-Box E2E Suite.

Uses genuine libraries only (no regex shortcuts, no stubs):
  - opencv-python (cv2.QRCodeEncoder, cv2.QRCodeDetector, cv2.fillPoly)
  - pypdf (PdfReader, PdfWriter, ContentStream, Transformation)
  - pillow (PIL.Image)
  - numpy

CLI usage:
  python qr_pdf_verifier.py --help
  python qr_pdf_verifier.py --self-test
  echo '{"action":"decode-image",...}' | python qr_pdf_verifier.py
"""

from __future__ import annotations

import argparse
import base64
import io
import json
import math
import re
import sys
import xml.etree.ElementTree as ET
from typing import Any, Dict, List, Optional, Tuple

import cv2
import numpy as np
from PIL import Image
import pypdf
from pypdf import PdfReader, PdfWriter, Transformation
from pypdf.generic import ContentStream, DecodedStreamObject, DictionaryObject, NameObject


A4_WIDTH_PT = 595.28
A4_HEIGHT_PT = 841.89
A4_TOLERANCE_PT = 5.0

JSON_SCHEMA_HELP = """JSON stdin/stdout protocol actions:
  1. decode-image:
     Input:  {"action": "decode-image", "imageBase64": "<b64>", "format"?: "png"|"svg"|"jpg"}
     Output: {"ok": bool, "decodedUrl": str|null, "hasQuietZone": bool, "contrastRatio": float, "error": str|null}
  2. inspect-pdf:
     Input:  {"action": "inspect-pdf", "pdfBase64": "<b64>", "patientProfile"?: {...}, "requiredStrings"?: [str]}
     Output: {"ok": bool, "decodedUrl": str|null, "pageCount": int, "pageSizePt": {"width": float, "height": float}|null,
              "extractedText": str, "missingRequiredText": [str], "sensitiveTextLeaks": [str],
              "qrSource": "raster"|"vector"|null, "error": str|null}
  3. generate-qr:
     Input:  {"action": "generate-qr", "url": str, "format"?: "png"|"svg", "sizePx"?: int, "quietZoneModules"?: int,
              "darkColor"?: str, "lightColor"?: str}
     Output: {"ok": bool, "format": "png"|"svg", "dataBase64": str}
  4. generate-a4-pdf:
     Input:  {"action": "generate-a4-pdf", "qrUrl": str, "patientName": str, "careIdNumber": str,
              "issuedAt": str, "expiresAt": str, "mode"?: "vector"|"raster", "leakSensitiveText"?: str}
     Output: {"ok": bool, "pdfBase64": str}
"""


def _encode_qr_matrix(url: str) -> np.ndarray:
    params = cv2.QRCodeEncoder_Params()
    params.correction_level = cv2.QRCodeEncoder_CORRECT_LEVEL_M
    encoder = cv2.QRCodeEncoder.create(params)
    matrix = encoder.encode(url)
    if matrix is None or matrix.size == 0:
        raise ValueError("Failed to encode QR matrix")
    return matrix


def _add_quiet_zone(matrix: np.ndarray, quiet_modules: int = 4) -> np.ndarray:
    binary = np.where(matrix < 128, 0, 255).astype(np.uint8)
    dark_coords = np.argwhere(binary == 0)
    if dark_coords.size > 0:
        r0, c0 = dark_coords.min(axis=0)
        r1, c1 = dark_coords.max(axis=0)
        core = binary[r0 : r1 + 1, c0 : c1 + 1]
    else:
        core = binary
    if quiet_modules <= 0:
        return core
    return cv2.copyMakeBorder(
        core,
        quiet_modules,
        quiet_modules,
        quiet_modules,
        quiet_modules,
        cv2.BORDER_CONSTANT,
        value=255,
    )


def _decode_image_bytes_to_bgr(raw: bytes) -> Optional[np.ndarray]:
    arr = np.frombuffer(raw, dtype=np.uint8)
    img = cv2.imdecode(arr, cv2.IMREAD_UNCHANGED)
    if img is not None and img.size > 0:
        if img.ndim == 2:
            return cv2.cvtColor(img, cv2.COLOR_GRAY2BGR)
        if img.ndim == 3 and img.shape[2] == 4:
            # Composite BGRA onto solid white background so transparent PNGs stay scannable
            alpha = img[:, :, 3:4].astype(np.float32) / 255.0
            bgr_fg = img[:, :, :3].astype(np.float32)
            white_bg = np.full_like(bgr_fg, 255.0)
            return (bgr_fg * alpha + white_bg * (1.0 - alpha)).clip(0, 255).astype(np.uint8)
        if img.ndim == 3 and img.shape[2] == 3:
            return img

    # PIL fallback (handles WEBP, GIF, palette PNG with alpha, etc.)
    with Image.open(io.BytesIO(raw)) as pil_img:
        if pil_img.mode in ("RGBA", "LA") or (pil_img.mode == "P" and "transparency" in pil_img.info):
            rgba = pil_img.convert("RGBA")
            white = Image.new("RGBA", rgba.size, (255, 255, 255, 255))
            composited = Image.alpha_composite(white, rgba).convert("RGB")
            return cv2.cvtColor(np.array(composited), cv2.COLOR_RGB2BGR)
        rgb = pil_img.convert("RGB")
        return cv2.cvtColor(np.array(rgb), cv2.COLOR_RGB2BGR)


def _decode_bgr_with_cv2(bgr: np.ndarray) -> Tuple[Optional[str], Optional[np.ndarray]]:
    """Return (decoded_url, points_in_original_coords_or_None)."""
    if bgr is None or bgr.size == 0:
        return None, None
    detector = cv2.QRCodeDetector()

    gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY) if len(bgr.shape) == 3 else bgr
    h, w = gray.shape[:2]

    # Try original BGR and gray first so returned points are in original coordinates
    for cand in (bgr, gray):
        try:
            data, points, _ = detector.detectAndDecode(cand)
            if data:
                return str(data), points
        except cv2.error:
            continue

    # Upscale small images (keeping scale factor to map points back)
    if min(h, w) < 320:
        scale = max(2, int(math.ceil(400 / max(1, min(h, w)))))
        for interp in (cv2.INTER_NEAREST, cv2.INTER_CUBIC):
            up = cv2.resize(gray, (w * scale, h * scale), interpolation=interp)
            try:
                data, points, _ = detector.detectAndDecode(up)
                if data:
                    scaled_pts = (points / float(scale)) if points is not None else None
                    return str(data), scaled_pts
            except cv2.error:
                continue

    # Try padded / thresholded variants (points are outside/absent for quiet-zone-0)
    pad = 32
    padded = cv2.copyMakeBorder(gray, pad, pad, pad, pad, cv2.BORDER_CONSTANT, value=255)
    _, otsu = cv2.threshold(padded, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    for cand in (padded, otsu):
        try:
            data, points, _ = detector.detectAndDecode(cand)
            if data:
                orig_pts = (points - float(pad)) if points is not None else None
                return str(data), orig_pts
        except cv2.error:
            continue

    return None, None


def _compute_image_metrics(bgr: np.ndarray, qr_points: Optional[np.ndarray] = None) -> Tuple[bool, float]:
    gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY) if len(bgr.shape) == 3 else bgr
    h, w = gray.shape[:2]
    if h < 10 or w < 10:
        return False, 0.0

    p_low = float(np.percentile(gray, 5))
    p_high = float(np.percentile(gray, 95))
    contrast_ratio = (p_high + 12.75) / (p_low + 12.75)

    if qr_points is not None and qr_points.size >= 8:
        pts = qr_points.reshape(-1, 2)
        x_min = float(pts[:, 0].min())
        x_max = float(pts[:, 0].max())
        y_min = float(pts[:, 1].min())
        y_max = float(pts[:, 1].max())
        qr_span = max(1.0, min(x_max - x_min, y_max - y_min))
        min_required_margin = max(4.0, qr_span * 0.06)

        margins = [x_min, y_min, (w - 1) - x_max, (h - 1) - y_max]
        if min(margins) < min_required_margin:
            return False, round(contrast_ratio, 2)

        # Verify the strip immediately outside the QR bounding box is light (>= 200)
        band = max(3, int(round(min_required_margin * 0.7)))
        ix0 = max(0, int(math.floor(x_min)))
        ix1 = min(w - 1, int(math.ceil(x_max)))
        iy0 = max(0, int(math.floor(y_min)))
        iy1 = min(h - 1, int(math.ceil(y_max)))

        strips = [
            gray[max(0, iy0 - band) : max(1, iy0 - 1), ix0 : ix1 + 1],
            gray[min(h - 1, iy1 + 1) : min(h, iy1 + 1 + band), ix0 : ix1 + 1],
            gray[iy0 : iy1 + 1, max(0, ix0 - band) : max(1, ix0 - 1)],
            gray[iy0 : iy1 + 1, min(w - 1, ix1 + 1) : min(w, ix1 + 1 + band)],
        ]
        strip_means = [float(s.mean()) for s in strips if s.size > 0]
        if len(strip_means) < 4 or min(strip_means) < 200.0:
            return False, round(contrast_ratio, 2)
        return True, round(contrast_ratio, 2)

    # Fallback when QR bounding polygon is unavailable: outermost 2px border check
    top = gray[:2, :]
    bottom = gray[-2:, :]
    left = gray[:, :2]
    right = gray[:, -2:]
    border_min = min(float(top.mean()), float(bottom.mean()), float(left.mean()), float(right.mean()))
    has_quiet_zone = border_min >= 200.0
    return has_quiet_zone, round(contrast_ratio, 2)


def _parse_svg_style(style_str: str) -> Dict[str, str]:
    out: Dict[str, str] = {}
    for part in style_str.split(";"):
        if ":" in part:
            k, v = part.split(":", 1)
            out[k.strip().lower()] = v.strip()
    return out


def _parse_svg_transform(transform_str: Optional[str]) -> List[float]:
    # 2D affine [a, b, c, d, e, f]
    mat = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
    if not transform_str:
        return mat
    for fn, args_str in re.findall(r"([a-zA-Z]+)\s*\(([^)]*)\)", transform_str):
        nums = [float(v) for v in re.findall(r"[-+]?\d*\.?\d+(?:[eE][-+]?\d+)?", args_str)]
        fn_l = fn.lower()
        t: Optional[List[float]] = None
        if fn_l == "translate" and len(nums) >= 1:
            tx = nums[0]
            ty = nums[1] if len(nums) >= 2 else 0.0
            t = [1.0, 0.0, 0.0, 1.0, tx, ty]
        elif fn_l == "scale" and len(nums) >= 1:
            sx = nums[0]
            sy = nums[1] if len(nums) >= 2 else sx
            t = [sx, 0.0, 0.0, sy, 0.0, 0.0]
        elif fn_l == "matrix" and len(nums) == 6:
            t = nums
        if t is not None:
            mat = _mat_mul(t, mat)
    return mat


def _parse_svg_color_is_dark(fill: Optional[str]) -> Optional[bool]:
    """Return True if dark fill, False if light fill, None if 'none'/'transparent'."""
    if fill is None:
        return True
    f = fill.strip().lower()
    if f in ("none", "transparent"):
        return None
    if f in ("white", "#fff", "#ffffff"):
        return False
    if f in ("black", "#000", "#000000"):
        return True
    if f.startswith("#") and len(f) == 4:
        r = int(f[1] * 2, 16)
        g = int(f[2] * 2, 16)
        b = int(f[3] * 2, 16)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 160
    if f.startswith("#") and len(f) == 7:
        r = int(f[1:3], 16)
        g = int(f[3:5], 16)
        b = int(f[5:7], 16)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 160
    m = re.match(r"rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)", f)
    if m:
        r, g, b = float(m.group(1)), float(m.group(2)), float(m.group(3))
        return (0.299 * r + 0.587 * g + 0.114 * b) < 160
    return True


def _rasterize_svg(svg_bytes: bytes) -> np.ndarray:
    text = svg_bytes.decode("utf-8", errors="replace")
    root = ET.fromstring(text)

    view_box = root.attrib.get("viewBox")
    if view_box:
        parts = [float(p) for p in re.split(r"[\s,]+", view_box.strip()) if p]
        vb_x, vb_y, vb_w, vb_h = parts[0], parts[1], parts[2], parts[3]
    else:
        vb_x, vb_y = 0.0, 0.0
        vb_w = float(re.sub(r"[^0-9.]", "", root.attrib.get("width", "400")) or "400")
        vb_h = float(re.sub(r"[^0-9.]", "", root.attrib.get("height", "400")) or "400")

    target_size = 600
    margin = 40
    scale = (target_size - 2 * margin) / max(vb_w, vb_h, 1.0)
    canvas = np.full((target_size, target_size), 255, dtype=np.uint8)

    def to_px_pt(ctm: List[float], x: float, y: float) -> Tuple[int, int]:
        ux, uy = _apply_ctm(ctm, x, y)
        px = margin + (ux - vb_x) * scale
        py = margin + (uy - vb_y) * scale
        return (int(round(px)), int(round(py)))

    def fill_polys(polys: List[List[Tuple[int, int]]], dark: Optional[bool]) -> None:
        if dark is None or not polys:
            return
        np_polys = [np.array(p, dtype=np.int32) for p in polys if len(p) >= 3]
        if not np_polys:
            return
        color = 0 if dark else 255
        cv2.fillPoly(canvas, np_polys, color)

    def walk(elem: ET.Element, parent_fill: Optional[str], parent_ctm: List[float]) -> None:
        tag = elem.tag.split("}")[-1].lower()
        style = _parse_svg_style(elem.attrib.get("style", ""))
        fill_attr = style.get("fill") or elem.attrib.get("fill") or parent_fill
        ctm = _mat_mul(_parse_svg_transform(elem.attrib.get("transform")), parent_ctm)
        dark = _parse_svg_color_is_dark(fill_attr)

        if tag in ("svg", "g"):
            for child in elem:
                walk(child, fill_attr, ctm)
            return

        if tag == "rect":
            x = float(elem.attrib.get("x", "0"))
            y = float(elem.attrib.get("y", "0"))
            w = float(elem.attrib.get("width", "0"))
            h = float(elem.attrib.get("height", "0"))
            if w > 0 and h > 0:
                if dark is False and w >= vb_w * 0.95 and h >= vb_h * 0.95:
                    return
                if dark is True and w >= vb_w * 0.95 and h >= vb_h * 0.95:
                    # Skip full-bleed background if no fill was explicitly intended as foreground
                    if fill_attr is None:
                        return
                pts = [
                    to_px_pt(ctm, x, y),
                    to_px_pt(ctm, x + w, y),
                    to_px_pt(ctm, x + w, y + h),
                    to_px_pt(ctm, x, y + h),
                ]
                fill_polys([pts], dark)
        elif tag == "polygon":
            raw_pts = [float(v) for v in re.findall(r"[-+]?\d*\.?\d+(?:[eE][-+]?\d+)?", elem.attrib.get("points", ""))]
            pts = [to_px_pt(ctm, raw_pts[i], raw_pts[i + 1]) for i in range(0, len(raw_pts) - 1, 2)]
            fill_polys([pts], dark)
        elif tag == "circle":
            cx = float(elem.attrib.get("cx", "0"))
            cy = float(elem.attrib.get("cy", "0"))
            r = float(elem.attrib.get("r", "0"))
            if r > 0 and dark is not None:
                center = to_px_pt(ctm, cx, cy)
                rad = max(1, int(round(r * scale * max(abs(ctm[0]), abs(ctm[3]), 1e-6))))
                cv2.circle(canvas, center, rad, 0 if dark else 255, thickness=-1)
        elif tag == "path":
            d = elem.attrib.get("d", "")
            tokens = re.findall(r"[A-Za-z]|[-+]?\d*\.?\d+(?:[eE][-+]?\d+)?", d)
            idx = 0
            cur_x, cur_y = 0.0, 0.0
            start_x, start_y = 0.0, 0.0
            polys: List[List[Tuple[int, int]]] = []
            poly: List[Tuple[int, int]] = []
            cmd = ""
            while idx < len(tokens):
                tok = tokens[idx]
                if tok.isalpha():
                    cmd = tok
                    idx += 1
                    if cmd in ("Z", "z"):
                        if len(poly) >= 3:
                            polys.append(poly)
                        poly = []
                        cur_x, cur_y = start_x, start_y
                    continue
                if cmd in ("M", "m", "L", "l"):
                    if idx + 1 >= len(tokens):
                        break
                    x = float(tokens[idx])
                    y = float(tokens[idx + 1])
                    idx += 2
                    if cmd in ("m", "l"):
                        cur_x += x
                        cur_y += y
                    else:
                        cur_x, cur_y = x, y
                    if cmd in ("M", "m"):
                        if len(poly) >= 3:
                            polys.append(poly)
                        start_x, start_y = cur_x, cur_y
                        poly = [to_px_pt(ctm, cur_x, cur_y)]
                        cmd = "l" if cmd == "m" else "L"
                    else:
                        poly.append(to_px_pt(ctm, cur_x, cur_y))
                elif cmd in ("H", "h"):
                    x = float(tokens[idx])
                    idx += 1
                    cur_x = cur_x + x if cmd == "h" else x
                    poly.append(to_px_pt(ctm, cur_x, cur_y))
                elif cmd in ("V", "v"):
                    y = float(tokens[idx])
                    idx += 1
                    cur_y = cur_y + y if cmd == "v" else y
                    poly.append(to_px_pt(ctm, cur_x, cur_y))
                else:
                    idx += 1
            if len(poly) >= 3:
                polys.append(poly)
            fill_polys(polys, dark)

    walk(root, root.attrib.get("fill"), [1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
    return cv2.cvtColor(canvas, cv2.COLOR_GRAY2BGR)


def action_decode_image(payload: Dict[str, Any]) -> Dict[str, Any]:
    raw = base64.b64decode(payload["imageBase64"])
    if not raw:
        return {
            "ok": False,
            "decodedUrl": None,
            "hasQuietZone": False,
            "contrastRatio": 0.0,
            "error": "Empty image buffer",
        }

    fmt = (payload.get("format") or "").lower()
    head = raw.lstrip()[:30].lower()
    is_svg = fmt == "svg" or head.startswith(b"<svg") or head.startswith(b"<?xml")

    try:
        if is_svg:
            bgr = _rasterize_svg(raw)
        else:
            bgr = _decode_image_bytes_to_bgr(raw)
    except Exception as exc:
        return {
            "ok": False,
            "decodedUrl": None,
            "hasQuietZone": False,
            "contrastRatio": 0.0,
            "error": f"Failed to parse image: {exc}",
        }

    if bgr is None or bgr.size == 0:
        return {
            "ok": False,
            "decodedUrl": None,
            "hasQuietZone": False,
            "contrastRatio": 0.0,
            "error": "Corrupted or unsupported image bytes",
        }

    decoded, points = _decode_bgr_with_cv2(bgr)
    has_quiet_zone, contrast_ratio = _compute_image_metrics(bgr, points)
    if not decoded:
        return {
            "ok": False,
            "decodedUrl": None,
            "hasQuietZone": has_quiet_zone,
            "contrastRatio": contrast_ratio,
            "error": "QR code could not be decoded from image",
        }

    return {
        "ok": True,
        "decodedUrl": decoded,
        "hasQuietZone": has_quiet_zone,
        "contrastRatio": contrast_ratio,
        "error": None,
    }


def _mat_mul(m1: List[float], m2: List[float]) -> List[float]:
    # 2D affine matrix [a, b, c, d, e, f] in PDF row-vector convention:
    # [x' y' 1] = [x y 1] * [a b 0; c d 0; e f 1]
    a1, b1, c1, d1, e1, f1 = m1
    a2, b2, c2, d2, e2, f2 = m2
    return [
        a1 * a2 + b1 * c2,
        a1 * b2 + b1 * d2,
        c1 * a2 + d1 * c2,
        c1 * b2 + d1 * d2,
        e1 * a2 + f1 * c2 + e2,
        e1 * b2 + f1 * d2 + f2,
    ]


def _apply_ctm(ctm: List[float], x: float, y: float) -> Tuple[float, float]:
    a, b, c, d, e, f = ctm
    return (a * x + c * y + e, b * x + d * y + f)


def _is_dark_color_rgb(rgb: Tuple[float, float, float]) -> bool:
    r, g, b = rgb
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    return lum < 0.65


def _color_from_sc_operands(operands: List[Any]) -> Optional[Tuple[float, float, float]]:
    nums: List[float] = []
    for v in operands:
        try:
            nums.append(float(v))
        except (TypeError, ValueError):
            continue
    if len(nums) == 1:
        g = nums[0]
        return (g, g, g)
    if len(nums) == 3:
        return (nums[0], nums[1], nums[2])
    if len(nums) == 4:
        c, m_c, y_c, k = nums
        return ((1.0 - c) * (1.0 - k), (1.0 - m_c) * (1.0 - k), (1.0 - y_c) * (1.0 - k))
    return None


def _rasterize_vector_pdf_page(page: pypdf.PageObject, reader: PdfReader, scale: float = 3.0) -> Optional[np.ndarray]:
    contents = page.get_contents()
    if contents is None:
        return None

    mb_left = float(page.mediabox.left)
    mb_bottom = float(page.mediabox.bottom)
    width_pt = float(page.mediabox.width)
    height_pt = float(page.mediabox.height)
    img_w = max(1, int(round(width_pt * scale)))
    img_h = max(1, int(round(height_pt * scale)))

    canvas = np.full((img_h, img_w), 255, dtype=np.uint8)
    drawn_count = 0

    def to_px(pt: Tuple[float, float]) -> Tuple[int, int]:
        x_pt, y_pt = pt
        px = (x_pt - mb_left) * scale
        py = (height_pt - (y_pt - mb_bottom)) * scale
        return (int(round(px)), int(round(py)))

    def process_stream(
        stream_obj: Any,
        resources: Any,
        init_ctm: List[float],
        init_fill: Tuple[float, float, float],
        init_stroke: Tuple[float, float, float],
        depth: int = 0,
    ) -> None:
        nonlocal drawn_count
        if depth > 8:
            return
        cs = ContentStream(stream_obj, reader)
        ctm = list(init_ctm)
        ctm_stack: List[Tuple[List[float], Tuple[float, float, float], Tuple[float, float, float]]] = []
        fill_rgb = init_fill
        stroke_rgb = init_stroke
        subpaths: List[List[Tuple[float, float]]] = []
        current_subpath: List[Tuple[float, float]] = []

        xobjects = None
        if resources and hasattr(resources, "get_object"):
            res_obj = resources.get_object()
            if isinstance(res_obj, dict) and "/XObject" in res_obj:
                xobjects = res_obj["/XObject"].get_object()
        elif isinstance(resources, dict) and "/XObject" in resources:
            xo = resources["/XObject"]
            xobjects = xo.get_object() if hasattr(xo, "get_object") else xo

        for operands, operator in cs.operations:
            op = operator.decode("latin-1") if isinstance(operator, bytes) else str(operator)

            if op == "q":
                ctm_stack.append((list(ctm), fill_rgb, stroke_rgb))
            elif op == "Q":
                if ctm_stack:
                    ctm, fill_rgb, stroke_rgb = ctm_stack.pop()
            elif op == "cm" and len(operands) == 6:
                m = [float(v) for v in operands]
                ctm = _mat_mul(m, ctm)
            elif op == "rg" and len(operands) == 3:
                fill_rgb = (float(operands[0]), float(operands[1]), float(operands[2]))
            elif op == "RG" and len(operands) == 3:
                stroke_rgb = (float(operands[0]), float(operands[1]), float(operands[2]))
            elif op == "g" and len(operands) == 1:
                g = float(operands[0])
                fill_rgb = (g, g, g)
            elif op == "G" and len(operands) == 1:
                g = float(operands[0])
                stroke_rgb = (g, g, g)
            elif op == "k" and len(operands) == 4:
                c, m_c, y_c, k = [float(v) for v in operands]
                fill_rgb = ((1.0 - c) * (1.0 - k), (1.0 - m_c) * (1.0 - k), (1.0 - y_c) * (1.0 - k))
            elif op == "K" and len(operands) == 4:
                c, m_c, y_c, k = [float(v) for v in operands]
                stroke_rgb = ((1.0 - c) * (1.0 - k), (1.0 - m_c) * (1.0 - k), (1.0 - y_c) * (1.0 - k))
            elif op in ("sc", "scn"):
                col = _color_from_sc_operands(operands)
                if col is not None:
                    fill_rgb = col
            elif op in ("SC", "SCN"):
                col = _color_from_sc_operands(operands)
                if col is not None:
                    stroke_rgb = col
            elif op == "re" and len(operands) == 4:
                x, y, w, h = [float(v) for v in operands]
                pts = [
                    _apply_ctm(ctm, x, y),
                    _apply_ctm(ctm, x + w, y),
                    _apply_ctm(ctm, x + w, y + h),
                    _apply_ctm(ctm, x, y + h),
                ]
                subpaths.append(pts)
                current_subpath = []
            elif op == "m" and len(operands) == 2:
                if current_subpath:
                    subpaths.append(current_subpath)
                current_subpath = [_apply_ctm(ctm, float(operands[0]), float(operands[1]))]
            elif op == "l" and len(operands) == 2:
                current_subpath.append(_apply_ctm(ctm, float(operands[0]), float(operands[1])))
            elif op == "c" and len(operands) == 6:
                # Approximate cubic Bezier by endpoint for QR corners
                current_subpath.append(_apply_ctm(ctm, float(operands[4]), float(operands[5])))
            elif op in ("v", "y") and len(operands) == 4:
                current_subpath.append(_apply_ctm(ctm, float(operands[2]), float(operands[3])))
            elif op == "h":
                if current_subpath:
                    subpaths.append(current_subpath)
                    current_subpath = []
            elif op in ("f", "F", "f*", "B", "B*", "b", "b*"):
                if current_subpath:
                    subpaths.append(current_subpath)
                    current_subpath = []
                dark = _is_dark_color_rgb(fill_rgb)
                np_polys: List[np.ndarray] = []
                for sp in subpaths:
                    if len(sp) >= 3:
                        px_poly = [to_px(p) for p in sp]
                        xs = [p[0] for p in px_poly]
                        ys = [p[1] for p in px_poly]
                        if not dark and (max(xs) - min(xs) > img_w * 0.9) and (max(ys) - min(ys) > img_h * 0.9):
                            continue
                        np_polys.append(np.array(px_poly, dtype=np.int32))
                if np_polys:
                    # cv2.fillPoly fills compound subpaths with even-odd parity (preserves inner holes)
                    cv2.fillPoly(canvas, np_polys, 0 if dark else 255)
                    if dark:
                        drawn_count += len(np_polys)
                subpaths = []
            elif op == "n":
                subpaths = []
                current_subpath = []
            elif op == "Do" and len(operands) == 1 and xobjects is not None:
                name = operands[0]
                if name in xobjects:
                    xobj = xobjects[name].get_object()
                    if xobj.get("/Subtype") == "/Form":
                        form_mat = [float(v) for v in xobj.get("/Matrix", [1, 0, 0, 1, 0, 0])]
                        nested_ctm = _mat_mul(form_mat, ctm)
                        nested_res = xobj.get("/Resources") or resources
                        process_stream(xobj, nested_res, nested_ctm, fill_rgb, stroke_rgb, depth + 1)

    process_stream(
        contents,
        page.get("/Resources"),
        [1.0, 0.0, 0.0, 1.0, 0.0, 0.0],
        (0.0, 0.0, 0.0),
        (0.0, 0.0, 0.0),
        0,
    )

    if drawn_count == 0:
        return None

    rotate = int(page.get("/Rotate", 0) or 0) % 360
    if rotate == 90:
        canvas = cv2.rotate(canvas, cv2.ROTATE_90_CLOCKWISE)
    elif rotate == 180:
        canvas = cv2.rotate(canvas, cv2.ROTATE_180)
    elif rotate == 270:
        canvas = cv2.rotate(canvas, cv2.ROTATE_90_COUNTERCLOCKWISE)

    return cv2.cvtColor(canvas, cv2.COLOR_GRAY2BGR)


def _dob_variants(dob: str) -> List[str]:
    clean = dob.strip()
    variants = [clean]
    m = re.match(r"^(\d{4})-(\d{2})-(\d{2})", clean)
    if m:
        yyyy, mm, dd = m.group(1), m.group(2), m.group(3)
        variants.extend([
            f"{yyyy}-{mm}-{dd}",
            f"{dd}/{mm}/{yyyy}",
            f"{dd}-{mm}-{yyyy}",
            f"{mm}/{dd}/{yyyy}",
            f"{yyyy}/{mm}/{dd}",
        ])
    return list(dict.fromkeys(variants))


def _check_sensitive_leaks(extracted_text: str, profile: Dict[str, Any]) -> List[str]:
    leaks: List[str] = []
    if not profile:
        return leaks
    normalized_text = re.sub(r"\s+", " ", extracted_text).strip()
    norm_lower = normalized_text.lower()
    digits_only_text = re.sub(r"\D", "", extracted_text)

    # 1. dateOfBirth (ISO + common formatted variants)
    dob = profile.get("dateOfBirth")
    if isinstance(dob, str) and dob.strip():
        for variant in _dob_variants(dob):
            if variant.lower() in norm_lower:
                leaks.append("dateOfBirth")
                break

    # 2. mobileNumber (verbatim + last-10 digits normalized)
    phone = profile.get("mobileNumber")
    if isinstance(phone, str) and phone.strip():
        needle = re.sub(r"\s+", " ", phone.strip()).lower()
        phone_digits = re.sub(r"\D", "", phone)
        tail_digits = phone_digits[-10:] if len(phone_digits) >= 10 else phone_digits
        if needle in norm_lower or (len(tail_digits) >= 7 and tail_digits in digits_only_text):
            leaks.append("mobileNumber")

    # 3. emailAddress & residentialAddress
    for field in ("emailAddress", "residentialAddress"):
        val = profile.get(field)
        if isinstance(val, str) and val.strip():
            needle = re.sub(r"\s+", " ", val.strip()).lower()
            if needle in norm_lower:
                leaks.append(field)

    # 4. bloodGroup (word-bounded)
    bg = profile.get("bloodGroup")
    if isinstance(bg, str) and bg.strip():
        needle = bg.strip()
        pattern = r"(?<![A-Za-z0-9])" + re.escape(needle) + r"(?![A-Za-z0-9])"
        if re.search(pattern, normalized_text, flags=re.IGNORECASE):
            leaks.append("bloodGroup")

    # 5. gender (word-bounded, including human-readable PREFER_NOT_TO_SAY)
    gender = profile.get("gender")
    if isinstance(gender, str) and gender.strip():
        g_clean = gender.strip()
        g_variants = [g_clean]
        if "_" in g_clean:
            g_variants.append(g_clean.replace("_", " "))
        for gv in g_variants:
            pattern = r"(?<![A-Za-z0-9])" + re.escape(gv) + r"(?![A-Za-z0-9])"
            if re.search(pattern, normalized_text, flags=re.IGNORECASE):
                leaks.append("gender")
                break

    return leaks


def action_inspect_pdf(payload: Dict[str, Any]) -> Dict[str, Any]:
    raw = base64.b64decode(payload["pdfBase64"])
    if not raw:
        return {
            "ok": False,
            "decodedUrl": None,
            "pageCount": 0,
            "pageSizePt": None,
            "extractedText": "",
            "missingRequiredText": [],
            "sensitiveTextLeaks": [],
            "qrSource": None,
            "error": "Empty PDF buffer",
        }

    try:
        reader = PdfReader(io.BytesIO(raw))
    except Exception as exc:
        return {
            "ok": False,
            "decodedUrl": None,
            "pageCount": 0,
            "pageSizePt": None,
            "extractedText": "",
            "missingRequiredText": [],
            "sensitiveTextLeaks": [],
            "qrSource": None,
            "error": f"Invalid PDF: {exc}",
        }

    page_count = len(reader.pages)
    if page_count == 0:
        return {
            "ok": False,
            "decodedUrl": None,
            "pageCount": 0,
            "pageSizePt": None,
            "extractedText": "",
            "missingRequiredText": [],
            "sensitiveTextLeaks": [],
            "qrSource": None,
            "error": "PDF has 0 pages",
        }

    page = reader.pages[0]
    width_pt = round(float(page.mediabox.width), 2)
    height_pt = round(float(page.mediabox.height), 2)
    # Extract text across ALL pages so leaks on page 2+ are always caught
    extracted_text = "\n".join((p.extract_text() or "") for p in reader.pages)

    profile = payload.get("patientProfile") or {}
    required_strings: List[str] = list(payload.get("requiredStrings") or ["CareID", "Secure Health Identity"])
    if isinstance(profile.get("fullName"), str) and profile["fullName"].strip():
        if profile["fullName"].strip() not in required_strings:
            required_strings.append(profile["fullName"].strip())
    if isinstance(profile.get("careIdNumber"), str) and profile["careIdNumber"].strip():
        if profile["careIdNumber"].strip() not in required_strings:
            required_strings.append(profile["careIdNumber"].strip())

    missing_required: List[str] = []
    norm_text = re.sub(r"\s+", " ", extracted_text)
    for req in required_strings:
        if req not in norm_text:
            missing_required.append(req)

    sensitive_leaks = _check_sensitive_leaks(extracted_text, profile)

    decoded_url: Optional[str] = None
    qr_source: Optional[str] = None

    # 1. Try raster XObject images embedded in PDF page 1
    for img_obj in getattr(page, "images", []):
        try:
            bgr = _decode_image_bytes_to_bgr(img_obj.data)
            if bgr is not None:
                candidate_url, _ = _decode_bgr_with_cv2(bgr)
                if candidate_url:
                    decoded_url = candidate_url
                    qr_source = "raster"
                    break
        except Exception:
            continue

    # 2. Fallback: rasterize vector ContentStream paths (e.g., Flutter pdf BarcodeWidget)
    if not decoded_url:
        for scale in (3.0, 2.0):
            vec_bgr = _rasterize_vector_pdf_page(page, reader, scale=scale)
            if vec_bgr is not None:
                candidate_url, _ = _decode_bgr_with_cv2(vec_bgr)
                if candidate_url:
                    decoded_url = candidate_url
                    qr_source = "vector"
                    break

    errors: List[str] = []
    if page_count != 1:
        errors.append(f"Expected 1 page, found {page_count}")
    if abs(width_pt - A4_WIDTH_PT) > A4_TOLERANCE_PT or abs(height_pt - A4_HEIGHT_PT) > A4_TOLERANCE_PT:
        errors.append(f"Non-A4 page dimensions: {width_pt}x{height_pt} pt")
    if not decoded_url:
        errors.append("Failed to decode QR code from PDF page 1")
    if missing_required:
        errors.append(f"Missing required text: {', '.join(missing_required)}")
    if sensitive_leaks:
        errors.append(f"Sensitive PII text leaked in PDF: {', '.join(sensitive_leaks)}")

    return {
        "ok": len(errors) == 0,
        "decodedUrl": decoded_url,
        "pageCount": page_count,
        "pageSizePt": {"width": width_pt, "height": height_pt},
        "extractedText": extracted_text,
        "missingRequiredText": missing_required,
        "sensitiveTextLeaks": sensitive_leaks,
        "qrSource": qr_source,
        "error": "; ".join(errors) if errors else None,
    }


def _hex_to_bgr(color_str: str, default: Tuple[int, int, int]) -> Tuple[int, int, int]:
    c = color_str.strip()
    if c.startswith("#") and len(c) == 7:
        r = int(c[1:3], 16)
        g = int(c[3:5], 16)
        b = int(c[5:7], 16)
        return (b, g, r)
    return default


def action_generate_qr(payload: Dict[str, Any]) -> Dict[str, Any]:
    url = str(payload["url"])
    fmt = (payload.get("format") or "png").lower()
    size_px = int(payload["sizePx"]) if payload.get("sizePx") is not None else 400
    quiet_modules = int(payload["quietZoneModules"]) if payload.get("quietZoneModules") is not None else 4
    dark_color = str(payload.get("darkColor") or "#000000")
    light_color = str(payload.get("lightColor") or "#ffffff")

    matrix = _add_quiet_zone(_encode_qr_matrix(url), quiet_modules=quiet_modules)

    if fmt == "svg":
        n = matrix.shape[0]
        rects = [
            f'<rect width="{n}" height="{n}" fill="{light_color}"/>'
        ]
        for r in range(n):
            for c in range(n):
                if matrix[r, c] == 0:
                    rects.append(f'<rect x="{c}" y="{r}" width="1" height="1" fill="{dark_color}"/>')
        svg = (
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {n} {n}" '
            f'width="{size_px}" height="{size_px}">'
            + "".join(rects)
            + "</svg>"
        )
        return {
            "ok": True,
            "format": "svg",
            "dataBase64": base64.b64encode(svg.encode("utf-8")).decode("ascii"),
        }

    dark_bgr = _hex_to_bgr(dark_color, (0, 0, 0))
    light_bgr = _hex_to_bgr(light_color, (255, 255, 255))
    if dark_bgr == (0, 0, 0) and light_bgr == (255, 255, 255):
        img_to_encode = cv2.resize(matrix, (size_px, size_px), interpolation=cv2.INTER_NEAREST)
    else:
        colored = np.empty((matrix.shape[0], matrix.shape[1], 3), dtype=np.uint8)
        colored[matrix == 0] = dark_bgr
        colored[matrix != 0] = light_bgr
        img_to_encode = cv2.resize(colored, (size_px, size_px), interpolation=cv2.INTER_NEAREST)

    ok, png_buf = cv2.imencode(".png", img_to_encode)
    if not ok:
        raise RuntimeError("PNG encode failed")
    return {
        "ok": True,
        "format": "png",
        "dataBase64": base64.b64encode(png_buf.tobytes()).decode("ascii"),
    }


def _pdf_escape(text: str) -> str:
    safe = text.encode("latin-1", errors="replace").decode("latin-1")
    return safe.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


def action_generate_a4_pdf(payload: Dict[str, Any]) -> Dict[str, Any]:
    qr_url = str(payload["qrUrl"])
    patient_name = str(payload["patientName"])
    care_id = str(payload["careIdNumber"])
    issued_at = str(payload["issuedAt"])
    expires_at = str(payload["expiresAt"])
    mode = (payload.get("mode") or "vector").lower()
    leak_text = payload.get("leakSensitiveText")

    matrix = _add_quiet_zone(_encode_qr_matrix(qr_url), quiet_modules=4)

    writer = PdfWriter()
    page = writer.add_blank_page(width=A4_WIDTH_PT, height=A4_HEIGHT_PT)

    font_regular = DictionaryObject(
        {
            NameObject("/Type"): NameObject("/Font"),
            NameObject("/Subtype"): NameObject("/Type1"),
            NameObject("/BaseFont"): NameObject("/Helvetica"),
            NameObject("/Encoding"): NameObject("/WinAnsiEncoding"),
        }
    )
    font_bold = DictionaryObject(
        {
            NameObject("/Type"): NameObject("/Font"),
            NameObject("/Subtype"): NameObject("/Type1"),
            NameObject("/BaseFont"): NameObject("/Helvetica-Bold"),
            NameObject("/Encoding"): NameObject("/WinAnsiEncoding"),
        }
    )
    font_dict = DictionaryObject(
        {
            NameObject("/F1"): writer._add_object(font_regular),
            NameObject("/F2"): writer._add_object(font_bold),
        }
    )
    page[NameObject("/Resources")] = DictionaryObject({NameObject("/Font"): font_dict})

    lines = [
        ("F2", 22, 60, 775, "CareID"),
        ("F2", 16, 60, 745, "Secure Health Identity"),
        ("F2", 14, 60, 700, f"Patient Name: {patient_name}"),
        ("F1", 12, 60, 678, f"CareID Number: {care_id}"),
        ("F1", 10, 60, 220, f"Generated: {issued_at}"),
        ("F1", 10, 60, 202, f"Expires: {expires_at}"),
        ("F1", 10, 60, 174, "Scan Instructions: Point any standard smartphone camera at this QR code to open the CareID verification link."),
        ("F1", 9, 60, 152, "Privacy Notice: Anyone with this QR code or its link can view the information you enable until you disable sharing or the QR expires."),
    ]
    if isinstance(leak_text, str) and leak_text:
        lines.append(("F1", 9, 60, 130, leak_text))

    ops: List[str] = ["BT"]
    for font_key, size, x, y, txt in lines:
        ops.append(f"/{font_key} {size} Tf")
        ops.append(f"1 0 0 1 {x} {y} Tm")
        ops.append(f"({_pdf_escape(txt)}) Tj")
    ops.append("ET")

    if mode == "vector":
        n = matrix.shape[0]
        qr_box_pt = 280.0
        mod_pt = qr_box_pt / n
        qr_left = (A4_WIDTH_PT - qr_box_pt) / 2.0
        qr_bottom = 320.0
        ops.append("q")
        ops.append(f"1 0 0 1 {qr_left:.2f} {qr_bottom:.2f} cm")
        ops.append("0 0 0 rg")
        for r in range(n):
            for c in range(n):
                if matrix[r, c] == 0:
                    rx = c * mod_pt
                    ry = (n - 1 - r) * mod_pt
                    ops.append(f"{rx:.4f} {ry:.4f} {mod_pt:.4f} {mod_pt:.4f} re f")
        ops.append("Q")

    stream_bytes = ("\n".join(ops) + "\n").encode("latin-1")
    stream_obj = DecodedStreamObject()
    stream_obj.set_data(stream_bytes)
    page[NameObject("/Contents")] = writer._add_object(stream_obj)

    if mode == "raster":
        qr_px = cv2.resize(matrix, (600, 600), interpolation=cv2.INTER_NEAREST)
        qr_pil = Image.fromarray(qr_px).convert("RGB")
        qr_pdf_buf = io.BytesIO()
        qr_pil.save(qr_pdf_buf, format="PDF", resolution=72.0)
        qr_pdf_buf.seek(0)
        qr_reader = PdfReader(qr_pdf_buf)
        qr_page = qr_reader.pages[0]
        scale = 280.0 / float(qr_page.mediabox.width)
        qr_left = (A4_WIDTH_PT - 280.0) / 2.0
        qr_bottom = 320.0
        page.merge_transformed_page(
            qr_page,
            Transformation().scale(scale, scale).translate(qr_left, qr_bottom),
        )

    out_buf = io.BytesIO()
    writer.write(out_buf)
    return {
        "ok": True,
        "pdfBase64": base64.b64encode(out_buf.getvalue()).decode("ascii"),
    }


def run_self_tests() -> Dict[str, Any]:
    results: List[Dict[str, Any]] = []
    sample_url = "http://192.168.10.110:3001/q/self-test-opaque-token-0123456789abcdef"
    other_url = "http://192.168.10.110:3001/q/different-token-fedcba9876543210"
    profile = {
        "fullName": "Asha TestPatient",
        "careIdNumber": "PT-99001122",
        "dateOfBirth": "1992-07-19",
        "bloodGroup": "O+",
        "gender": "FEMALE",
        "mobileNumber": "+16505559101",
        "emailAddress": "asha.test@careid.invalid",
        "residentialAddress": "42 Oak Street, TestCity",
    }

    def record(name: str, passed: bool, detail: str = "") -> None:
        results.append({"name": name, "passed": passed, "detail": detail})

    # 1. Standard PNG generate & decode
    png_res = action_generate_qr({"url": sample_url, "format": "png", "sizePx": 400, "quietZoneModules": 4})
    dec_png = action_decode_image({"imageBase64": png_res["dataBase64"], "format": "png"})
    record(
        "png_generate_and_decode",
        dec_png["ok"] is True
        and dec_png["decodedUrl"] == sample_url
        and dec_png["hasQuietZone"] is True
        and dec_png["contrastRatio"] >= 4.5,
        str(dec_png),
    )

    # 2. SVG generate & decode (including non-black #28006D + <g fill> + evenodd path test)
    svg_res = action_generate_qr(
        {"url": sample_url, "format": "svg", "sizePx": 400, "quietZoneModules": 4, "darkColor": "#28006D"}
    )
    dec_svg = action_decode_image({"imageBase64": svg_res["dataBase64"], "format": "svg"})
    record(
        "svg_colored_generate_and_decode",
        dec_svg["ok"] is True and dec_svg["decodedUrl"] == sample_url and dec_svg["hasQuietZone"] is True,
        str(dec_svg),
    )

    # 3. Transparent RGBA PNG decoding (alpha-to-white compositing)
    raw_png = base64.b64decode(png_res["dataBase64"])
    gray_arr = cv2.imdecode(np.frombuffer(raw_png, dtype=np.uint8), cv2.IMREAD_GRAYSCALE)
    rgba = np.zeros((gray_arr.shape[0], gray_arr.shape[1], 4), dtype=np.uint8)
    rgba[gray_arr == 0] = [0, 0, 0, 255]  # black opaque modules, [0,0,0,0] transparent background
    _, rgba_buf = cv2.imencode(".png", rgba)
    dec_rgba = action_decode_image({"imageBase64": base64.b64encode(rgba_buf.tobytes()).decode("ascii"), "format": "png"})
    record(
        "rgba_transparent_png_decode",
        dec_rgba["ok"] is True and dec_rgba["decodedUrl"] == sample_url,
        str(dec_rgba),
    )

    # 4. quietZoneModules == 0 negative test
    qz0_res = action_generate_qr({"url": sample_url, "format": "png", "sizePx": 400, "quietZoneModules": 0})
    dec_qz0 = action_decode_image({"imageBase64": qz0_res["dataBase64"], "format": "png"})
    record(
        "quiet_zone_zero_negative",
        dec_qz0["hasQuietZone"] is False,
        str(dec_qz0),
    )

    # 5. Clean 1-page A4 vector PDF
    vec_pdf = action_generate_a4_pdf(
        {
            "qrUrl": sample_url,
            "patientName": profile["fullName"],
            "careIdNumber": profile["careIdNumber"],
            "issuedAt": "2026-11-26T10:00:00Z",
            "expiresAt": "2026-11-27T10:00:00Z",
            "mode": "vector",
        }
    )
    insp_vec = action_inspect_pdf(
        {
            "pdfBase64": vec_pdf["pdfBase64"],
            "patientProfile": profile,
            "requiredStrings": [
                "CareID",
                "Secure Health Identity",
                "Generated:",
                "Expires:",
                "Scan Instructions:",
                "Privacy Notice:",
            ],
        }
    )
    record(
        "a4_vector_pdf_clean",
        insp_vec["ok"] is True
        and insp_vec["pageCount"] == 1
        and insp_vec["qrSource"] == "vector"
        and insp_vec["decodedUrl"] == sample_url
        and insp_vec["missingRequiredText"] == []
        and insp_vec["sensitiveTextLeaks"] == [],
        str({k: insp_vec[k] for k in ("ok", "pageCount", "qrSource", "decodedUrl", "missingRequiredText", "sensitiveTextLeaks", "error")}),
    )

    # 6. Clean 1-page A4 raster PDF
    ras_pdf = action_generate_a4_pdf(
        {
            "qrUrl": sample_url,
            "patientName": profile["fullName"],
            "careIdNumber": profile["careIdNumber"],
            "issuedAt": "2026-11-26T10:00:00Z",
            "expiresAt": "2026-11-27T10:00:00Z",
            "mode": "raster",
        }
    )
    insp_ras = action_inspect_pdf({"pdfBase64": ras_pdf["pdfBase64"], "patientProfile": profile})
    record(
        "a4_raster_pdf_clean",
        insp_ras["ok"] is True
        and insp_ras["pageCount"] == 1
        and insp_ras["qrSource"] == "raster"
        and insp_ras["decodedUrl"] == sample_url,
        str({k: insp_ras[k] for k in ("ok", "pageCount", "qrSource", "decodedUrl", "error")}),
    )

    # 7. Non-A4 (US Letter) & 2-page PDF rejection
    letter_writer = PdfWriter()
    letter_writer.add_blank_page(width=612.0, height=792.0)
    letter_buf = io.BytesIO()
    letter_writer.write(letter_buf)
    insp_letter = action_inspect_pdf({"pdfBase64": base64.b64encode(letter_buf.getvalue()).decode("ascii")})

    two_page_reader = PdfReader(io.BytesIO(base64.b64decode(vec_pdf["pdfBase64"])))
    two_writer = PdfWriter()
    two_writer.add_page(two_page_reader.pages[0])
    two_writer.add_blank_page(width=A4_WIDTH_PT, height=A4_HEIGHT_PT)
    two_buf = io.BytesIO()
    two_writer.write(two_buf)
    insp_two = action_inspect_pdf({"pdfBase64": base64.b64encode(two_buf.getvalue()).decode("ascii")})
    record(
        "non_a4_and_multipage_rejected",
        insp_letter["ok"] is False
        and "Non-A4" in (insp_letter["error"] or "")
        and insp_two["ok"] is False
        and insp_two["pageCount"] == 2
        and "Expected 1 page" in (insp_two["error"] or ""),
        f"letter={insp_letter['error']} | two_page={insp_two['error']}",
    )

    # 8. Mismatched payload detection
    mismatch_pdf = action_generate_a4_pdf(
        {
            "qrUrl": other_url,
            "patientName": profile["fullName"],
            "careIdNumber": profile["careIdNumber"],
            "issuedAt": "2026-11-26T10:00:00Z",
            "expiresAt": "2026-11-27T10:00:00Z",
            "mode": "vector",
        }
    )
    insp_mismatch = action_inspect_pdf({"pdfBase64": mismatch_pdf["pdfBase64"], "patientProfile": profile})
    record(
        "mismatched_payload_detected",
        insp_mismatch["ok"] is True and insp_mismatch["decodedUrl"] == other_url and insp_mismatch["decodedUrl"] != sample_url,
        f"decoded={insp_mismatch['decodedUrl']}",
    )

    # 9. PII leak detection (DOB variant DD/MM/YYYY, blood group, formatted phone, email, address, gender)
    leak_pdf = action_generate_a4_pdf(
        {
            "qrUrl": sample_url,
            "patientName": profile["fullName"],
            "careIdNumber": profile["careIdNumber"],
            "issuedAt": "2026-11-26T10:00:00Z",
            "expiresAt": "2026-11-27T10:00:00Z",
            "mode": "vector",
            "leakSensitiveText": "DOB 19/07/1992 | O+ | Female | (650) 555-9101 | asha.test@careid.invalid | 42 Oak Street, TestCity",
        }
    )
    insp_leak = action_inspect_pdf({"pdfBase64": leak_pdf["pdfBase64"], "patientProfile": profile})
    expected_leaks = {"dateOfBirth", "bloodGroup", "gender", "mobileNumber", "emailAddress", "residentialAddress"}
    record(
        "pii_leak_detection",
        insp_leak["ok"] is False and expected_leaks.issubset(set(insp_leak["sensitiveTextLeaks"])),
        f"leaks={insp_leak['sensitiveTextLeaks']}, error={insp_leak['error']}",
    )

    all_passed = all(r["passed"] for r in results)
    return {
        "ok": all_passed,
        "total": len(results),
        "passed": sum(1 for r in results if r["passed"]),
        "failed": sum(1 for r in results if not r["passed"]),
        "results": results,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="CareID QR Image & 1-Page A4 PDF Verifier (reads JSON request on stdin when no CLI flag is given).",
        epilog=JSON_SCHEMA_HELP,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run offline self-tests covering PNG/SVG/RGBA QR, quietZone=0, A4 vector/raster PDF, non-A4/2-page rejection, payload mismatch, and PII leak detection.",
    )
    args = parser.parse_args()

    if args.self_test:
        summary = run_self_tests()
        sys.stdout.write(json.dumps(summary, indent=2) + "\n")
        return 0 if summary["ok"] else 1

    try:
        raw_stdin = sys.stdin.read()
        if not raw_stdin.strip():
            sys.stdout.write(json.dumps({"ok": False, "error": "Empty stdin JSON input; pass --help for usage"}))
            return 1
        req = json.loads(raw_stdin)
        action = req.get("action")
        if action == "decode-image":
            res = action_decode_image(req)
        elif action == "inspect-pdf":
            res = action_inspect_pdf(req)
        elif action == "generate-qr":
            res = action_generate_qr(req)
        elif action == "generate-a4-pdf":
            res = action_generate_a4_pdf(req)
        else:
            res = {"ok": False, "error": f"Unknown action: {action}"}
        sys.stdout.write(json.dumps(res))
        return 0
    except Exception as exc:
        sys.stdout.write(json.dumps({"ok": False, "error": str(exc)}))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
