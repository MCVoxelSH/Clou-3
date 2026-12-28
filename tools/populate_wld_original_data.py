#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""
Extract original character, tool, and vehicle values from a Der Clou! 2 WLD.

The binary WLD parser is provided by:
https://github.com/IvanMartynenko/unpackWLD
Clone that repository and pass its directory with --unpackwld-dir.

Example:
	python3 tools/populate_wld_original_data.py "Clou2 - Kopie.wld" --unpackwld-dir ../unpackWLD

The script replaces data/wld_original_data.json and regenerates the ToolData, CharacterData, and VehicleData resources.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_WLD = REPOSITORY_ROOT / "Clou2 - Kopie.wld"
DEFAULT_OUTPUT = REPOSITORY_ROOT / "data" / "wld_original_data.json"
DEFAULT_TOOLS_OUTPUT_DIR = REPOSITORY_ROOT / "data" / "tools"
DEFAULT_CHARACTERS_OUTPUT_DIR = REPOSITORY_ROOT / "data" / "characters"
DEFAULT_VEHICLES_OUTPUT_DIR = REPOSITORY_ROOT / "data" / "vehicles"

TOOL_DEFINITIONS = (
	{
		"tool_id": "Crowbar",
		"display_name": "Brecheisen",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/Crowbar.tscn",
		"source_name": "Brecheisen",
		"sort_order": 0,
		"starting_count": 12,
	},
	{
		"tool_id": "SolderingIron",
		"display_name": "Lötkolben",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/soldering_iron.tscn",
		"source_name": "Electric_Kit",
		"sort_order": 1,
		"starting_count": 12,
	},
	{
		"tool_id": "Axe",
		"display_name": "Axt",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/Axe.tscn",
		"source_name": "Axt",
		"sort_order": 2,
		"starting_count": 12,
	},
	{
		"tool_id": "Drill",
		"display_name": "Bohrmaschine",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/drill.tscn",
		"source_name": "Drill",
		"sort_order": 3,
		"starting_count": 12,
	},
	{
		"tool_id": "Lockpick",
		"display_name": "Dietrich",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/lockpick.tscn",
		"source_name": "Dietrich",
		"sort_order": 4,
		"starting_count": 12,
	},
	{
		"tool_id": "HandDrill",
		"display_name": "Handbohrer",
		"scene": "res://assets/Scenes/Items/Tools/Inventory Item/hand_drill.tscn",
		"source_name": "Handbohrer",
		"sort_order": 5,
		"starting_count": 12,
	},
)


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


def _normalise_source_name(value: str) -> str:
	result = value.lower()
	for character in ["_", " ", "-", "(", ")", "[", "]", "'", "."]:
		result = result.replace(character, "")
	return result


def resolve_tool_records(original_data: dict[str, Any]) -> list[tuple[dict[str, Any], dict[str, Any]]]:
	tools = original_data.get("tools", {})
	prepared: list[tuple[dict[str, Any], dict[str, Any]]] = []
	for definition in TOOL_DEFINITIONS:
		expected_name = _normalise_source_name(str(definition["source_name"]))
		matches = [
			(str(object_id), record)
			for object_id, records in tools.items()
			for record in records
			if _normalise_source_name(str(record.get("source_name", ""))) == expected_name
		]
		if len(matches) != 1:
			raise RuntimeError(
				f'Expected exactly one WLD record named {definition["source_name"]!r} '
				f'for {definition["tool_id"]}; found {len(matches)}.'
			)
		object_id, record = matches[0]
		try:
			resolved_id = int(object_id)
		except ValueError as error:
			raise RuntimeError(
				f'WLD key {object_id!r} for {definition["tool_id"]} is not numeric.'
			) from error
		resolved_definition = dict(definition)
		resolved_definition["source_model_id"] = resolved_id
		prepared.append((resolved_definition, record))
	return prepared


def _gd_quote(value: str) -> str:
	return json.dumps(value, ensure_ascii=False)


def _gd_float(value: float) -> str:
	result = format(float(value), ".9g")
	if "." not in result and "e" not in result.lower():
		result += ".0"
	return result


def _gd_float_array(values: list[float]) -> str:
	return "Array[float]([" + ", ".join(_gd_float(value) for value in values) + "])"


def build_tool_resource(
	definition: dict[str, Any],
	original: dict[str, Any],
) -> str:
	applicability = original.get("applicability", {})
	noise = original.get("noise", {})
	tool_efficiencies = [
		float(original.get("pick_locks", 0.0)) * 100.0,
		float(original.get("pick_safes", 0.0)) * 100.0,
		# In the original WLD, the Alarm/High-Tech effectiveness is stored in
		# applicability.high_tech; alarm_systems is zero for these tool records.
		float(applicability.get("high_tech", 0.0)) * 100.0,
	]
	material_efficiencies = [
		float(applicability.get("wood", 0.0)) * 100.0,
		float(applicability.get("steel", 0.0)) * 100.0,
		float(applicability.get("glass", 0.0)) * 100.0,
		float(applicability.get("high_tech", 0.0)) * 100.0,
	]
	loudness = [
		float(noise.get("wood", 0.0)) * 100.0,
		float(noise.get("steel", 0.0)) * 100.0,
		float(noise.get("glass", 0.0)) * 100.0,
		float(noise.get("high_tech", 0.0)) * 100.0,
	]
	raw_weight = float(original.get("weight", 0.0))
	gameplay_weight = raw_weight * 100.0
	value = int(round(float(original.get("value", 0.0))))

	lines = [
		'[gd_resource type="Resource" script_class="ToolData" load_steps=3 format=3]',
		"",
		f'[ext_resource type="Script" path={_gd_quote("res://assets/scripts/tool_data.gd")} id="1_script"]',
		f'[ext_resource type="PackedScene" path={_gd_quote(str(definition["scene"]))} id="2_scene"]',
		"",
		"[resource]",
		'script = ExtResource("1_script")',
		f'tool_id = {_gd_quote(str(definition["tool_id"]))}',
		f'display_name = {_gd_quote(str(definition["display_name"]))}',
		'scene = ExtResource("2_scene")',
		f'sort_order = {int(definition["sort_order"])}',
		f'starting_count = {int(definition["starting_count"])}',
		f'weight = {_gd_float(gameplay_weight)}',
		f'value = {value}',
		f'tool_efficencies = {_gd_float_array(tool_efficiencies)}',
		f'material_efficencies = {_gd_float_array(material_efficiencies)}',
		f'loudness = {_gd_float_array(loudness)}',
		f'damaging = {str(bool(original.get("damaging", False))).lower()}',
		"",
		"has_original_wld_data = true",
		f'wld_source_model_id = {int(definition["source_model_id"])}',
		f'original_wld_source_name = {_gd_quote(str(original.get("source_name", "")))}',
		f'original_weight = {_gd_float(raw_weight)}',
		f'wld_strength = {_gd_float(float(original.get("strength", 0.0)))}',
		f'wld_volume = {_gd_float(float(original.get("volume", 0.0)))}',
		"",
	]
	return "\n".join(lines)


def write_tool_resources(original_data: dict[str, Any], output_dir: Path) -> list[Path]:
	# WLD object indices vary between files; resolve the six records by name.
	prepared = resolve_tool_records(original_data)

	output_dir.mkdir(parents=True, exist_ok=True)
	written: list[Path] = []
	for definition, original in prepared:
		target = output_dir / f'{definition["tool_id"]}.tres'
		target.write_text(
			build_tool_resource(definition, original),
			encoding="utf-8",
		)
		written.append(target)
	return written



def _resource_name_normalise(value: str) -> str:
    return "".join(character.casefold() for character in value if character.isalnum())


def _resource_name_variants(value: str) -> list[str]:
    variants: list[str] = []
    current = value.strip()
    while current:
        normalised = _resource_name_normalise(current)
        if normalised and normalised not in variants:
            variants.append(normalised)
        new_value = re.sub(
            r"(?:[_\s.-]+)(?:2|3|4|d|test|streets|anim)$",
            "",
            current,
            flags=re.IGNORECASE,
        )
        if new_value == current:
            break
        current = new_value.strip()
    return variants


def _resource_identity(path: Path, content: str) -> tuple[str, str]:
    display_match = re.search(
        r'(?m)^display_name\s*=\s*("(?:\\.|[^"\\])*")\s*$', content
    )
    display_name = json.loads(display_match.group(1)) if display_match else path.stem
    model_paths = re.findall(r'path="([^"]+\.glb)"', content)
    model_name = Path(model_paths[0]).stem if model_paths else path.stem
    model_name = re.sub(r"_\d+$", "", model_name)
    return display_name, model_name


def _resolve_resource_record(section: str, path: Path, content: str, original_data: dict[str, Any]):
    display_name, model_name = _resource_identity(path, content)
    candidates: dict[str, int] = {}
    rank = 0
    for candidate in (model_name, display_name, re.sub(r"_\d+$", "", path.stem)):
        for variant in _resource_name_variants(candidate):
            candidates.setdefault(variant, rank)
            rank += 1

    matches = []
    for object_id, records in original_data.get(section, {}).items():
        for record in records:
            id_rank = candidates.get(_resource_name_normalise(str(record.get("source_id", ""))), 10**9)
            name_rank = candidates.get(_resource_name_normalise(str(record.get("source_name", ""))), 10**9)
            if id_rank == 10**9 and name_rank == 10**9:
                continue
            matches.append(((id_rank, name_rank), str(object_id), record))
    if not matches:
        return None
    matches.sort(key=lambda item: item[0])
    best_score = matches[0][0]
    best = [item for item in matches if item[0] == best_score]
    if len(best) > 1:
        first = best[0][2]
        if any(item[2] != first for item in best[1:]):
            details = [f"{item[1]}:{item[2].get('source_name')} ({item[2].get('source_id')})" for item in best]
            raise RuntimeError(f"Ambiguous {section} WLD match for {path.name}: {details}")
    return best[0][1], best[0][2]


def _set_resource_property(content: str, key: str, value: str, path: Path) -> str:
    pattern = re.compile(rf"(?m)^{re.escape(key)}\s*=.*$")
    count = len(pattern.findall(content))
    if count > 1:
        raise RuntimeError(f"Duplicate property {key!r} in {path}.")
    if count == 1:
        return pattern.sub(f"{key} = {value}", content, count=1)
    if "[resource]" not in content:
        raise RuntimeError(f"No [resource] section in {path}.")
    return content.rstrip() + f"\n{key} = {value}\n"


def _godot_float(value: float) -> str:
    result = format(float(value), ".9g")
    if "." not in result and "e" not in result.lower():
        result += ".0"
    return result


def _godot_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def _godot_float_array(values: list[float]) -> str:
    return "Array[float]([" + ", ".join(_godot_float(value) for value in values) + "])"


def _godot_int_array(values: list[int]) -> str:
    return "Array[int]([" + ", ".join(str(int(value)) for value in values) + "])"


def write_character_resources(original_data: dict[str, Any], output_dir: Path) -> tuple[list[Path], list[str]]:
    written: list[Path] = []
    skipped: list[str] = []
    for path in sorted(output_dir.glob("*.tres")):
        content = path.read_text(encoding="utf-8")
        if 'script_class="CharacterData"' not in content:
            continue
        resolved = _resolve_resource_record("characters", path, content, original_data)
        if resolved is None:
            skipped.append(path.name)
            continue
        object_id, original = resolved
        custom = [float(value) for value in original.get("custom_values", [])]
        skills = [0, 0, 0]
        if len(custom) >= 5:
           skills = [
	       int(custom[2] * 100.0 + 0.5),
	       int(custom[3] * 100.0 + 0.5),
	       int(custom[0] * 100.0 + 0.5)
            ]
        body_weight = custom[1] if len(custom) >= 2 else 0.0
        capacity = custom[5] if len(custom) >= 6 else 0.0
        properties = {
            "skills": _godot_int_array(skills),
            "speed": _godot_float(float(original.get("speed", 0.0))),
            "max_capacity": _godot_float(capacity),
            "has_original_wld_data": "true",
            "source_model_id": str(int(object_id)),
            "original_wld_source_name": _godot_string(str(original.get("source_name", ""))),
            "original_wld_character_type": str(int(original.get("character_type", -1))),
            "original_wld_occupation": _godot_string(str(original.get("occupation", ""))),
            "original_wld_speed": _godot_float(float(original.get("speed", 0.0))),
            "body_weight": _godot_float(body_weight),
            "has_original_body_weight": str(body_weight > 0.0).lower(),
            "has_original_carry_capacity": str(capacity > 0.0).lower(),
            "original_wld_custom_values": _godot_float_array(custom),
        }
        for key, value in properties.items():
            content = _set_resource_property(content, key, value, path)
        path.write_text(content, encoding="utf-8")
        written.append(path)
    return written, skipped


def write_vehicle_resources(original_data: dict[str, Any], output_dir: Path) -> tuple[list[Path], list[str]]:
    written: list[Path] = []
    skipped: list[str] = []
    for path in sorted(output_dir.glob("*.tres")):
        content = path.read_text(encoding="utf-8")
        if 'script_class="VehicleData"' not in content:
            continue
        resolved = _resolve_resource_record("vehicles", path, content, original_data)
        if resolved is None:
            skipped.append(path.name)
            continue
        object_id, original = resolved
        raw_capacity = float(original.get("transport_space", 0.0))
        properties = {
            "max_capacity": _godot_float(raw_capacity * 100.0),
            "has_original_wld_data": "true",
            "source_model_id": str(int(object_id)),
            "original_wld_source_name": _godot_string(str(original.get("source_name", ""))),
            "original_transport_space": _godot_float(raw_capacity * 100.0),
            "original_transport_space_raw": _godot_float(raw_capacity),
            "original_max_speed": _godot_float(float(original.get("max_speed", 0.0))),
            "original_acceleration": _godot_float(float(original.get("acceleration", 0.0))),
            "original_value": _godot_float(float(original.get("value", 0.0))),
            "original_handling": _godot_float(float(original.get("driving", 0.0))),
        }
        for key, value in properties.items():
            content = _set_resource_property(content, key, value, path)
        path.write_text(content, encoding="utf-8")
        written.append(path)
    return written, skipped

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
	parser.add_argument(
		"--tools-output-dir",
		type=Path,
		default=DEFAULT_TOOLS_OUTPUT_DIR,
		help=f"Directory for generated ToolData resources (default: {DEFAULT_TOOLS_OUTPUT_DIR})",
	)
	parser.add_argument(
		"--characters-output-dir",
		type=Path,
		default=DEFAULT_CHARACTERS_OUTPUT_DIR,
		help=f"Directory for generated CharacterData values (default: {DEFAULT_CHARACTERS_OUTPUT_DIR})",
	)
	parser.add_argument(
		"--vehicles-output-dir",
		type=Path,
		default=DEFAULT_VEHICLES_OUTPUT_DIR,
		help=f"Directory for generated VehicleData values (default: {DEFAULT_VEHICLES_OUTPUT_DIR})",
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

	tool_resources = write_tool_resources(original_data, args.tools_output_dir)
	character_resources, skipped_characters = write_character_resources(original_data, args.characters_output_dir)
	vehicle_resources, skipped_vehicles = write_vehicle_resources(original_data, args.vehicles_output_dir)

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
	print(f"ToolData resources written to {args.tools_output_dir} ({len(tool_resources)} tools).")
	print(f"CharacterData resources updated: {len(character_resources)}; skipped without WLD match: {len(skipped_characters)}.")
	print(f"VehicleData resources updated: {len(vehicle_resources)}; skipped without WLD match: {len(skipped_vehicles)}.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
