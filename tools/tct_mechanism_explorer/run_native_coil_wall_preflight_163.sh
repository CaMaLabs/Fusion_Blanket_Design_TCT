#!/usr/bin/env bash
set -euo pipefail
exec "${TCT_PYTHON:?Use the research worker runtime wrapper}" tools/tct_mechanism_explorer/native_coil_wall_preflight_163.py
