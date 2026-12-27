#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Extract original character, tool, and vehicle values from a Der Clou! 2 WLD.

The binary WLD parser is provided by:
https://github.com/IvanMartynenko/unpackWLD
Clone that repository and pass its directory with --unpackwld-dir.

Example:
	python3 tools/populate_wld_original_data.py "Clou2 - Kopie.wld" --unpackwld-dir ../unpackWLD

The output replaces data/wld_original_data.json unless --output is supplied.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_WLD = REPOSITORY_ROOT / "Clou2 - Kopie.wld"
DEFAULT_OUTPUT = REPOSITORY_ROOT / "data" / "wld_original_data.json"


def load_wld_parser(unpackwld_dir: Path):
	if not unpackwld_dir.is_dir():
		raise FileNotFoundError(f"unpackWLD repository not found: {unpackwld_dir}")
	if not (unpackwld_dir / "common" / "wld_unpacking.py").is_file():
		raise FileNotFoundError(
			f"No common/wld_unpacking.py found in {unpackwld_dir}. "
			"Use the unpackWLD repository from IvanMartynenko."
		)

	sys.path.insert(0, str(unpackwld_dir.resolve()))
	try:
		from common.wld_unpacking import unpack_wld_to_data
	except ImportError as error:
		raise RuntimeError(
			"Could not import unpack_wld_to_data from unpackWLD. "
			"Check that the full repository was cloned."
		) from error

	return unpack_wld_to_data


def build_original_data(wld_data: dict[str, Any]) -> dict[str, Any]:
	result: dict[str, Any] = {
		"schema_version": 1,
		"characters": {},
		"vehicles": {},
		"tools": {},
	}

	for obj in wld_data.get("objects", []):
		info = obj.get("info", {})
		opts = info.get("opts", {})
		info_type = int(opts.get("type", -1))
		object_id = str(obj.get("index", ""))
		if not object_id or object_id == "0":
			continue

		source_name = str(obj.get("name", ""))
		source_id = str(opts.get("id", ""))
		values = opts.get("info", {})

		if info_type == 2:
			record = {
				"source_name": source_name,
				"source_id": source_id,
				"weight": float(values.get("weight", 0.0)),
				"value": float(values.get("value", 0.0)),
				"strength": float(values.get("strength", 0.0)),
				"pick_locks": float(values.get("pick_locks", 0.0)),
				"pick_safes": float(values.get("pick_safes", 0.0)),
				"alarm_systems": float(values.get("alarm_systems", 0.0)),
				"volume": float(values.get("volume", 0.0)),
				"damaging": bool(values.get("damaging", False)),
				"applicability": {
					"glass": float(values.get("applicability", {}).get("glass", 0.0)),
					"wood": float(values.get("applicability", {}).get("wood", 0.0)),
					"steel": float(values.get("applicability", {}).get("steel", 0.0)),
					"high_tech": float(values.get("applicability", {}).get("high_tech", 0.0)),
				},
				"noise": {
					"glass": float(values.get("noise", {}).get("glass", 0.0)),
					"wood": float(values.get("noise", {}).get("wood", 0.0)),
					"steel": float(values.get("noise", {}).get("steel", 0.0)),
					"high_tech": float(values.get("noise", {}).get("high_tech", 0.0)),
				},
			}
			result["tools"].setdefault(object_id, []).append(record)

		elif info_type in (4, 5, 6):
			custom = info.get("custom", {})
			record = {
				"source_name": source_name,
				"source_id": source_id,
				"character_type": info_type,
				"speed": float(values.get("speed", 0.0)),
				"occupation": str(values.get("occupation", "")),
				"custom_values": [
					float(value) for value in custom.get("values", [])
				],
			}
			result["characters"].setdefault(object_id, []).append(record)

		elif info_type == 9:
			record = {
				"source_name": source_name,
				"source_id": source_id,
				"transport_space": float(values.get("transp_space", 0.0)),
				"max_speed": float(values.get("max_speed", 0.0)),
				"acceleration": float(values.get("acceleration", 0.0)),
				"value": float(values.get("value", 0.0)),
				"driving": float(values.get("driving", 0.0)),
			}
			result["vehicles"].setdefault(object_id, []).append(record)

	for section in ("characters", "vehicles", "tools"):
		result[section] = dict(
			sorted(result[section].items(), key=lambda item: int(item[0]))
		)

	return result


def main() -> int:
	parser = argparse.ArgumentParser(
		description="Populate data/wld_original_data.json from the original Clou! 2 WLD."
	)
	parser.add_argument(
		"wld",
		nargs="?",
		type=Path,
		default=DEFAULT_WLD,
		help=f"Original .wld file (default: {DEFAULT_WLD})",
	)
	parser.add_argument(
		"--unpackwld-dir",
		type=Path,
		required=True,
		help="Path to a clone of https://github.com/IvanMartynenko/unpackWLD",
	)
	parser.add_argument(
		"--output",
		type=Path,
		default=DEFAULT_OUTPUT,
		help=f"Output JSON path (default: {DEFAULT_OUTPUT})",
	)
	args = parser.parse_args()

	if not args.wld.is_file():
		parser.error(f"WLD file does not exist: {args.wld}")

	unpack_wld_to_data = load_wld_parser(args.unpackwld_dir)
	print(f"Reading original WLD: {args.wld}")
	wld_data = unpack_wld_to_data(str(args.wld))
	original_data = build_original_data(wld_data)

	counts = {
		section: sum(len(records) for records in original_data[section].values())
		for section in ("characters", "vehicles", "tools")
	}
	if not any(counts.values()):
		raise RuntimeError(
			"No characters, vehicles, or tools were found. "
			"Check that this is the original Der Clou! 2 WLD file."
		)

	args.output.parent.mkdir(parents=True, exist_ok=True)
	args.output.write_text(
		json.dumps(original_data, ensure_ascii=False, indent=2) + "\n",
		encoding="utf-8",
	)

	print(
		"Original WLD data written to "
		f"{args.output} (characters: {counts['characters']}, "
		f"vehicles: {counts['vehicles']}, tools: {counts['tools']})."
	)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
