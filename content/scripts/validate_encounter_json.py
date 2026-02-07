#!/usr/bin/env python3
"""
Simple JSON validator script.
Takes a file path and checks if the file contains valid JSON.
"""

import json
import sys
from pathlib import Path


def validate_scene(scene, scene_index, total_scenes):
    """
    Validates a single scene object against the data model.

    Args:
        scene: Scene object to validate
        scene_index: Index of this scene in the scenes array
        total_scenes: Total number of scenes in the array

    Returns:
        tuple: (is_valid, error_message)
    """
    if not isinstance(scene, dict):
        return False, f"Scene at index {scene_index} must be an object"

    if 'id' not in scene:
        return False, f"Scene {scene_index}: Missing required field 'id'"

    if not isinstance(scene['id'], (int, float)):
        return False, f"Scene {scene_index}: 'id' must be a number"

    if scene['id'] != scene_index:
        return False, f"Scene {scene_index}: 'id' must be the same as scene index"

    # Rule 1: image_bg is always present and must match pattern
    if 'image_bg' not in scene:
        return False, f"Scene {scene_index}: Missing required field 'image_bg'"

    if not isinstance(scene['image_bg'], str):
        return False, f"Scene {scene_index}: 'image_bg' must be a string"

    if scene['image_bg'] == '':
        return False, f"Scene {scene_index}: 'image_bg' cannot be an empty string"

    scene_id = scene['id']
    expected_bg = f"{scene_id}_image_bg.webp"
    if scene['image_bg'] != expected_bg:
        return False, f"Scene {scene_index}: 'image_bg' must be '{expected_bg}', got '{scene['image_bg']}'"

    # Rule 2-1: image_fg_left_top may be absent, but if present must match pattern and not be empty
    if 'image_fg_left_top' in scene:
        if not isinstance(scene['image_fg_left_top'], str):
            return False, f"Scene {scene_index}: 'image_fg_left_top' must be a string"

        if scene['image_fg_left_top'] == '':
            return False, f"Scene {scene_index}: 'image_fg_left_top' cannot be an empty string"

        expected_char = f"{scene_id}_image_fg_left_top.webp"
        if scene['image_fg_left_top'] != expected_char:
            return False, f"Scene {scene_index}: 'image_fg_left_top' must be '{expected_char}', got '{scene['image_fg_left_top']}'"

    # Rule 2-2: image_fg_left may be absent, but if present must match pattern and not be empty
    if 'image_fg_left' in scene:
        if not isinstance(scene['image_fg_left'], str):
            return False, f"Scene {scene_index}: 'image_fg_left' must be a string"

        if scene['image_fg_left'] == '':
            return False, f"Scene {scene_index}: 'image_fg_left' cannot be an empty string"

        expected_char = f"{scene_id}_image_fg_left.webp"
        if scene['image_fg_left'] != expected_char:
            return False, f"Scene {scene_index}: 'image_fg_left' must be '{expected_char}', got '{scene['image_fg_left']}'"

    # Rule 2-3: image_fg_center_top may be absent, but if present must match pattern and not be empty
    if 'image_fg_center_top' in scene:
        if not isinstance(scene['image_fg_center_top'], str):
            return False, f"Scene {scene_index}: 'image_fg_center_top' must be a string"

        if scene['image_fg_center_top'] == '':
            return False, f"Scene {scene_index}: 'image_fg_center_top' cannot be an empty string"

        expected_char = f"{scene_id}_image_fg_center_top.webp"
        if scene['image_fg_center_top'] != expected_char:
            return False, f"Scene {scene_index}: 'image_fg_center_top' must be '{expected_char}', got '{scene['image_fg_center_top']}'"

    # Rule 2-4: image_fg_center may be absent, but if present must match pattern and not be empty
    if 'image_fg_center' in scene:
        if not isinstance(scene['image_fg_center'], str):
            return False, f"Scene {scene_index}: 'image_fg_center' must be a string"

        if scene['image_fg_center'] == '':
            return False, f"Scene {scene_index}: 'image_fg_center' cannot be an empty string"

        expected_char = f"{scene_id}_image_fg_center.webp"
        if scene['image_fg_center'] != expected_char:
            return False, f"Scene {scene_index}: 'image_fg_center' must be '{expected_char}', got '{scene['image_fg_center']}'"

    # Rule 2-5: image_fg_right_top may be absent, but if present must match pattern and not be empty
    if 'image_fg_right_top' in scene:
        if not isinstance(scene['image_fg_right_top'], str):
            return False, f"Scene {scene_index}: 'image_fg_right_top' must be a string"

        if scene['image_fg_right_top'] == '':
            return False, f"Scene {scene_index}: 'image_fg_right_top' cannot be an empty string"

        expected_char = f"{scene_id}_image_fg_right_top.webp"
        if scene['image_fg_right_top'] != expected_char:
            return False, f"Scene {scene_index}: 'image_fg_right_top' must be '{expected_char}', got '{scene['image_fg_right_top']}'"

    # Rule 2-6: image_fg_right may be absent, but if present must match pattern and not be empty
    if 'image_fg_right' in scene:
        if not isinstance(scene['image_fg_right'], str):
            return False, f"Scene {scene_index}: 'image_fg_right' must be a string"

        if scene['image_fg_right'] == '':
            return False, f"Scene {scene_index}: 'image_fg_right' cannot be an empty string"

        expected_char = f"{scene_id}_image_fg_right.webp"
        if scene['image_fg_right'] != expected_char:
            return False, f"Scene {scene_index}: 'image_fg_right' must be '{expected_char}', got '{scene['image_fg_right']}'"

    # Rule 3: dialogue may be absent, max length 280, cannot be empty if present
    if 'dialogue' in scene:
        if not isinstance(scene['dialogue'], str):
            return False, f"Scene {scene_index}: 'dialogue' must be a string"

        if scene['dialogue'] == '':
            return False, f"Scene {scene_index}: 'dialogue' cannot be an empty string"

        if len(scene['dialogue']) > 280:
            return False, f"Scene {scene_index}: 'dialogue' exceeds max length of 280 characters ({len(scene['dialogue'])} characters)"

    # Rule 4: choices array may be absent, but if present must be validated
    if 'choices' in scene:
        if not isinstance(scene['choices'], list):
            return False, f"Scene {scene_index}: 'choices' must be an array"

        # Choices array must have length of 2 or 3
        if len(scene['choices']) < 2 or len(scene['choices']) > 3:
            return False, f"Scene {scene_index}: 'choices' array must have 2 or 3 elements, got {len(scene['choices'])}"

        for choice_index, choice in enumerate(scene['choices']):
            if not isinstance(choice, dict):
                return False, f"Scene {scene_index}, choice {choice_index}: must be an object"

            # id and label are required
            if 'id' not in choice:
                return False, f"Scene {scene_index}, choice {choice_index}: Missing required field 'id'"

            if not isinstance(choice['id'], (int, float)):
                return False, f"Scene {scene_index}, choice {choice_index}: 'id' must be a number"

            if 'label' not in choice:
                return False, f"Scene {scene_index}, choice {choice_index}: Missing required field 'label'"

            if not isinstance(choice['label'], str):
                return False, f"Scene {scene_index}, choice {choice_index}: 'label' must be a string"

            # label must be string version of id
            if choice['label'] != str(int(choice['id'])):
                return False, f"Scene {scene_index}, choice {choice_index}: 'label' must be string version of 'id' (expected '{int(choice['id'])}', got '{choice['label']}')"

            # dialogue may be absent, max length 280, cannot be empty if present
            if 'dialogue' in choice:
                if not isinstance(choice['dialogue'], str):
                    return False, f"Scene {scene_index}, choice {choice_index}: 'dialogue' must be a string"

                if choice['dialogue'] == '':
                    return False, f"Scene {scene_index}, choice {choice_index}: 'dialogue' cannot be an empty string"

                if len(choice['dialogue']) > 280:
                    return False, f"Scene {scene_index}, choice {choice_index}: 'dialogue' exceeds max length of 280 characters ({len(choice['dialogue'])} characters)"

            # proceed may be absent, max length 16, cannot be empty if present
            if 'proceed' in choice:
                if not isinstance(choice['proceed'], str):
                    return False, f"Scene {scene_index}, choice {choice_index}: 'proceed' must be a string"

                if choice['proceed'] == '':
                    return False, f"Scene {scene_index}, choice {choice_index}: 'proceed' cannot be an empty string"

                if len(choice['proceed']) > 16:
                    return False, f"Scene {scene_index}, choice {choice_index}: 'proceed' exceeds max length of 16 characters ({len(choice['proceed'])} characters)"

            # offset may be absent, must be valid based on remaining scenes
            if 'offset' in choice:
                if not isinstance(choice['offset'], (int, float)):
                    return False, f"Scene {scene_index}, choice {choice_index}: 'offset' must be a number"

                # offset must be 1 less than number of scenes remaining
                scenes_remaining = total_scenes - scene_index - 1
                max_offset = max(0, scenes_remaining - 1)

                if choice['offset'] > max_offset:
                    return False, f"Scene {scene_index}, choice {choice_index}: 'offset' is {choice['offset']} but max allowed is {max_offset} (scenes remaining: {scenes_remaining})"

                if choice['offset'] < 0:
                    return False, f"Scene {scene_index}, choice {choice_index}: 'offset' cannot be negative"

    # Rule 5: proceed may be absent, max length 16, cannot be empty if present
    if 'proceed' in scene:
        if not isinstance(scene['proceed'], str):
            return False, f"Scene {scene_index}, scene {scene_index}: 'proceed' must be a string"

        if scene['proceed'] == '':
            return False, f"Scene {scene_index}, scene {scene_index}: 'proceed' cannot be an empty string"

        if len(scene['proceed']) > 16:
            return False, f"Scene {scene_index}, scene {scene_index}: 'proceed' exceeds max length of 16 characters ({len(scene['proceed'])} characters)"
 
    # Rule 6: offset may be absent, must be valid based on remaining scenes
    if 'offset' in scene:
        if not isinstance(scene['offset'], (int, float)):
            return False, f"Scene {scene_index}: 'offset' must be a number"

        # offset must be 1 less than number of scenes remaining
        scenes_remaining = total_scenes - scene_index - 1
        max_offset = max(0, scenes_remaining - 1)

        if scene['offset'] > max_offset:
            return False, f"Scene {scene_index}: 'offset' is {scene['offset']} but max allowed is {max_offset} (scenes remaining: {scenes_remaining})"

        if scene['offset'] < 0:
            return False, f"Scene {scene_index}: 'offset' cannot be negative"

    # Rule 7: _outfit may be absent, but cannot be empty if present
    if '_outfit' in scene:
        if not isinstance(scene['_outfit'], str):
            return False, f"Scene {scene_index}: '_outfit' must be a string"

        if scene['_outfit'] == '':
            return False, f"Scene {scene_index}: '_outfit' cannot be an empty string"

    # Rule 8: _setting is always present
    if '_setting' not in scene:
        return False, f"Scene {scene_index}: Missing required field '_setting'"

    if not isinstance(scene['_setting'], str):
        return False, f"Scene {scene_index}: '_setting' must be a string"

    if scene['_setting'] == '':
        return False, f"Scene {scene_index}: '_setting' cannot be an empty string"

    return True, None


def validate_data_model(data):
    """
    Validates that the data matches the expected model:
    {
        "id": <number>,
        "title": <string>,
        "_character": <string>,
        "scenes": <array>
    }

    Args:
        data: Parsed JSON data to validate

    Returns:
        tuple: (is_valid, error_message)
    """
    # Check if data is a dictionary
    if not isinstance(data, dict):
        return False, "Root element must be an object, not an array or primitive"

    # Check for required fields
    required_fields = ['id', 'title', '_character', 'scenes']
    missing_fields = [field for field in required_fields if field not in data]

    if missing_fields:
        return False, f"Missing required fields: {', '.join(missing_fields)}"

    # Validate field types
    if not isinstance(data['id'], (int, float)):
        return False, f"Field 'id' must be a number, got {type(data['id']).__name__}"

    if not isinstance(data['title'], str):
        return False, f"Field 'title' must be a string, got {type(data['title']).__name__}"

    if data['title'] == '':
        return False, f"Field 'title' cannot be an empty string"

    if not isinstance(data['_character'], str):
        return False, f"Field '_character' must be a string, got {type(data['_character']).__name__}"

    if data['_character'] == '':
        return False, f"Field '_character' cannot be an empty string"

    if not isinstance(data['scenes'], list):
        return False, f"Field 'scenes' must be an array, got {type(data['scenes']).__name__}"

    if len(data['scenes']) == 0:
        return False, f"Field 'scenes' array must be greater than length 0."

    # Validate each scene in the scenes array
    total_scenes = len(data['scenes'])
    for scene_index, scene in enumerate(data['scenes']):
        is_valid, error_msg = validate_scene(scene, scene_index, total_scenes)
        if not is_valid:
            return False, error_msg

    return True, None


def validate_json_file(filepath, validate_model=False):
    """
    Validates whether a file contains valid JSON and optionally validates the data model.

    Args:
        filepath: Path to the JSON file to validate
        validate_model: If True, also validates against the expected data model

    Returns:
        bool: True if valid JSON (and valid model if checked), False otherwise
    """
    try:
        # Check if file exists
        if not Path(filepath).exists():
            print(f"Error: File '{filepath}' does not exist.")
            return False

        # Try to open and parse the JSON file
        with open(filepath, 'r', encoding='utf-8') as file:
            data = json.load(file)

        print(f"✓ '{filepath}' is valid JSON.")

        # Validate data model if requested
        if validate_model:
            is_valid, error_msg = validate_data_model(data)
            if not is_valid:
                print(f"✗ Data model validation failed: {error_msg}")
                return False
            print(f"✓ Data model is valid (validated {len(data.get('scenes', []))} scene(s)).")

        return True

    except json.JSONDecodeError as e:
        print(f"✗ '{filepath}' is NOT valid JSON.")
        print(f"Error details: {e}")
        return False

    except Exception as e:
        print(f"Error reading file: {e}")
        return False


if __name__ == "__main__":
    # Parse arguments
    validate_model = False
    file_path = None

    if len(sys.argv) < 2:
        print("Usage: python validate_json.py <path_to_json_file> [--validate-model]")
        print("\nOptions:")
        print("  --validate-model    Also validate against data model (id, title, scenes)")
        sys.exit(1)

    # Check for flags
    for arg in sys.argv[1:]:
        if arg == "--validate-model":
            validate_model = True
        else:
            file_path = arg

    if not file_path:
        print("Error: No file path provided")
        sys.exit(1)

    is_valid = validate_json_file(file_path, validate_model)

    # Exit with appropriate code
    sys.exit(0 if is_valid else 1)
