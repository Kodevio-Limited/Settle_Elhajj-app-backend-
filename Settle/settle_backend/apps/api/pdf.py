"""Tiny dependency-free readable PDF writer for account data exports."""
from textwrap import wrap


def _escape(text):
    return (str(text).replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
            .replace("\u2019", "'").replace("\u2018", "'").replace("\u201c", '"')
            .replace("\u201d", '"').replace("\u2013", "-").replace("\u2014", "-")
            .replace("\u2022", "-").encode("latin-1", "replace").decode("latin-1"))


def build_export_pdf(payload):
    """Return a readable multi-page PDF document for an account export payload."""
    user = payload.get("profile") or {}
    household = payload.get("household") or {}
    plan = payload.get("plan") or {}
    lines = [
        "SETTLE - MY DATA EXPORT",
        f"Exported: {payload.get('exported_at', '')}",
        f"Name: {user.get('first_name', '')} {user.get('last_name', '')}".strip(),
        f"Email: {user.get('email') or ''}",
        "",
        "HOUSEHOLD",
        f"Province: {household.get('province', '')}  City: {household.get('city', '')}",
        f"Stage: {household.get('move_stage', '')}",
        "Members:",
    ]
    for m in household.get("members", []):
        lines.append(f"  - {m.get('nickname', '')} ({m.get('role', '')}, age range: {m.get('age_range', '')})")
    summary = plan.get("summary") or {}
    lines += ["", "PLAN SUMMARY", f"Tasks: {summary.get('total', 0)}  Done: {summary.get('done', 0)}  Progress: {summary.get('percent', 0)}%"]
    for stage in plan.get("stages", []):
        lines.append("")
        lines.append(f"STAGE: {stage.get('title', '')}")
        for t in stage.get("tasks", []):
            states = ", ".join(f"{m.get('member_name')}: {m.get('state')}" for m in t.get("members", []))
            lines.append(f"  - {t.get('title', '')} [{t.get('state', '')}] {states}")
            for why in t.get("why") or []:
                lines.append(f"      why: {why}")
    consents = payload.get("consents") or []
    lines += ["", "CONSENTS"]
    for c in consents:
        lines.append(f"  - {c.get('kind')}: {'granted' if c.get('granted') else 'not granted'} ({c.get('created_at', '')})")
    reminders = payload.get("reminders") or []
    if reminders:
        lines += ["", "REMINDERS"]
        for r in reminders:
            lines.append(f"  - {r.get('task_title', '')} for {r.get('member_name', '')} at {r.get('fire_at', '')}")

    # wrap and paginate
    max_chars = 92
    wrapped = []
    for line in lines:
        if not line:
            wrapped.append("")
            continue
        indent = len(line) - len(line.lstrip(" "))
        parts = wrap(line, width=max_chars) or [""]
        wrapped.append(parts[0])
        for part in parts[1:]:
            wrapped.append(" " * min(indent + 2, 20) + part)
    per_page = 48
    pages = [wrapped[i:i + per_page] for i in range(0, len(wrapped), per_page)] or [[""]]

    objects = []
    # 1 catalog, 2 pages, 3 font
    kids = " ".join(f"{4 + i * 2} 0 R" for i in range(len(pages)))
    objects.append("<< /Type /Catalog /Pages 2 0 R >>")
    objects.append(f"<< /Type /Pages /Kids [{kids}] /Count {len(pages)} >>")
    objects.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    for i, page_lines in enumerate(pages):
        content_id = 5 + i * 2
        stream_lines = ["BT", "/F1 10 Tf", "50 800 Td", "14 TL"]
        for line in page_lines:
            stream_lines.append(f"({_escape(line)}) Tj T*")
        stream_lines.append("ET")
        stream = "\n".join(stream_lines)
        objects.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R >> >> /Contents {content_id} 0 R >>")
        objects.append(f"<< /Length {len(stream.encode('latin-1'))} >>\nstream\n{stream}\nendstream")

    out = "%PDF-1.4\n"
    offsets = [0]
    for idx, obj in enumerate(objects, start=1):
        offsets.append(len(out.encode("latin-1")))
        out += f"{idx} 0 obj\n{obj}\nendobj\n"
    xref_pos = len(out.encode("latin-1"))
    out += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n"
    for off in offsets[1:]:
        out += f"{off:010d} 00000 n \n"
    out += f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n"
    return out.encode("latin-1")
