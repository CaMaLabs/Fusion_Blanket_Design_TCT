#!/usr/bin/env python3
"""Bounded TJ-II shot 40000 CGI access audit. Diagnostic only; never ingests waveforms."""
import json
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

OUT = Path("validation_runs/tjii_40000_waveform_access_audit_162")
OUT.mkdir(parents=True, exist_ok=True)
BASE = "https://info.fusion.ciemat.es/cgi-bin/"
# Exact institutional API examples from CIEMAT IR1532, Appendix A.
PROBES = [
    ("signal_inventory", BASE + "TJII_getlist.cgi?shot=40000"),
    ("LOP01_1200_1210ms", BASE + "TJII_getdata.cgi?shot=40000&signal=LOP01&tstart=1200&tstop=1210"),
]
records = []
for label, url in PROBES:
    item = {"name": label, "url": url, "http_status": None, "content_type": None,
            "response_bytes": 0, "response_truncated": False, "json_complete": False,
            "top_level_keys": [], "error": None}
    req = urllib.request.Request(url, headers={
        "User-Agent": "CaMaLabs-TCT-readonly-metadata-audit/1.0",
        "Accept": "application/json", "Range": "bytes=0-16383"})
    try:
        with urllib.request.urlopen(req, timeout=15) as response:
            blob = response.read(16385)
            item["http_status"] = getattr(response, "status", None)
            item["content_type"] = response.headers.get("Content-Type")
            item["response_bytes"] = min(len(blob), 16384)
            item["response_truncated"] = len(blob) > 16384
            if not item["response_truncated"]:
                try:
                    obj = json.loads(blob.decode("utf-8"))
                    item["json_complete"] = True
                    if isinstance(obj, dict):
                        item["top_level_keys"] = sorted(str(k) for k in obj.keys())[:40]
                except (UnicodeDecodeError, ValueError):
                    pass
    except urllib.error.HTTPError as exc:
        item["http_status"] = exc.code
        item["error"] = "HTTP " + str(exc.code)
    except Exception as exc:
        item["error"] = type(exc).__name__ + ": " + str(exc)[:200]
    records.append(item)

inventory_ok = records[0]["json_complete"] and records[0]["http_status"] == 200
signal_ok = records[1]["json_complete"] and records[1]["http_status"] == 200
summary = {
    "schema_version": 1,
    "job_id": "20261204-162-tjii-40000-waveform-access-audit",
    "timestamp_utc": datetime.now(timezone.utc).isoformat(),
    "machine": "TJ-II",
    "shot_ids": [40000],
    "fuel_track": "fuel_agnostic_control",
    "source": "https://info.fusion.ciemat.es/InternalReport/IR1532.pdf",
    "source_type": "institutional_API_documentation",
    "classification": ("TJII_40000_BOUNDED_ACCESS_PROBED" if (inventory_ok or signal_ok)
                       else "TJII_40000_REMOTE_ACCESS_UNVERIFIED"),
    "probes": records,
    "signal_inventory_json_accessible": inventory_ok,
    "bounded_signal_json_accessible": signal_ok,
    "waveform_ingested": False,
    "signal_units_verified": False,
    "clock_reference_verified": False,
    "sample_spacing_verified": False,
    "license_verified": False,
    "scientific_validation": False,
    "native_solver_ready": False,
    "claim_boundary": "Only HTTP/JSON access diagnostic. No waveform ingested or calibrated; no causal TCT experiment or p-B11 fidelity claim. Endpoint failures are infrastructure/access uncertainty, not negative physics.",
    "next_gate": "Verify complete shot/channel metadata, units, timebase, provenance and access/license before separate waveform ingest; no science successor automatically authorized."
}
(OUT / "summary.json").write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n")
print(json.dumps(summary, indent=2, sort_keys=True))
