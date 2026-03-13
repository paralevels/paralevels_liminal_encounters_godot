#!/usr/bin/env python3
"""
JSON validator script for encounters data model.
Validates catalog structure with encounters array.
"""

import json
import sys
from pathlib import Path


def validate_encounter(encounter, encounter_index, parent_id):
    """
    Validates a single encounter object against the data model.
    
    Args:
        encounter: Encounter object to validate
        encounter_index: Index of this encounter in the encounters array
        parent_id: The parent catalog's id for validation
        
    Returns:
        tuple: (is_valid, error_message)
    """
    if not isinstance(encounter, dict):
        return False, f"Encounter at index {encounter_index} must be an object"
    
    # Rule 1: All fields must be present
    required_fields = ['id', 'catalog_id', 'title', 'code']
    missing_fields = [field for field in required_fields if field not in encounter]
    
    if missing_fields:
        return False, f"Encounter {encounter_index}: Missing required fields: {', '.join(missing_fields)}"
    
    # Validate field types
    if not isinstance(encounter['id'], (int, float)):
        return False, f"Encounter {encounter_index}: 'id' must be a number, got {type(encounter['id']).__name__}"
    
    if not isinstance(encounter['catalog_id'], (int, float)):
        return False, f"Encounter {encounter_index}: 'catalog_id' must be a number, got {type(encounter['catalog_id']).__name__}"
    
    if not isinstance(encounter['title'], str):
        return False, f"Encounter {encounter_index}: 'title' must be a string, got {type(encounter['title']).__name__}"
    
    if not isinstance(encounter['code'], (int, float)):
        return False, f"Encounter {encounter_index}: 'code' must be a number, got {type(encounter['code']).__name__}"

    valid_codes = {100, 101, 102}
    if encounter['code'] not in valid_codes:
        return False, f"Encounter {encounter_index}: 'code' has an invalid value {encounter['code']}. Valid codes are {sorted(list(valid_codes))}."
    
    # Validate that fields are not empty (for string fields)
    if encounter['title'] == '':
        return False, f"Encounter {encounter_index}: 'title' cannot be an empty string"
    
    # Validate title length (max 64 characters)
    if len(encounter['title']) > 64:
        return False, f"Encounter {encounter_index}: 'title' exceeds max length of 64 characters ({len(encounter['title'])} characters)"
    
    # Rule 4: Encounter id must be under 1000000 and under 10000000
    encounter_id = int(encounter['id'])
    if encounter_id < 1000000:
        return False, f"Encounter {encounter_index}: 'id' must be greater than 1000000, got {encounter_id}"
    
    if encounter_id >= 10000000:
        return False, f"Encounter {encounter_index}: 'id' must be under 10000000, got {encounter_id}"
    
    # Rule 5: Encounter's catalog_id must match the parent's id
    catalog_id = int(encounter['catalog_id'])
    if catalog_id != parent_id:
        return False, f"Encounter {encounter_index}: 'catalog_id' must match parent id (expected {parent_id}, got {catalog_id})"
    
    return True, None


def validate_data_model(data):
    """
    Validates that the data matches the expected catalog model:
    {
        "id": <number>,
        "title": <string>,
        "code": <number>,
        "encounters": <array>
    }
    
    Args:
        data: Parsed JSON data to validate
        
    Returns:
        tuple: (is_valid, error_message)
    """
    # Check if data is a dictionary
    if not isinstance(data, dict):
        return False, "Root element must be an object, not an array or primitive"
    
    # Rule 1: All fields must be present
    required_fields = ['id', 'title', 'code', 'encounters']
    missing_fields = [field for field in required_fields if field not in data]
    
    if missing_fields:
        return False, f"Missing required fields: {', '.join(missing_fields)}"
    
    # Validate field types
    if not isinstance(data['id'], (int, float)):
        return False, f"Field 'id' must be a number, got {type(data['id']).__name__}"
    
    if not isinstance(data['title'], str):
        return False, f"Field 'title' must be a string, got {type(data['title']).__name__}"
    
    if not isinstance(data['code'], (int, float)):
        return False, f"Field 'code' must be a number, got {type(data['code']).__name__}"

    valid_codes = {100, 101, 102}
    if data['code'] not in valid_codes:
        return False, f"Field 'code' has an invalid value {data['code']}. Valid codes are {sorted(list(valid_codes))}."
    
    if not isinstance(data['encounters'], list):
        return False, f"Field 'encounters' must be an array, got {type(data['encounters']).__name__}"
    
    # Validate that string fields are not empty
    if data['title'] == '':
        return False, "Field 'title' cannot be an empty string"
    
    # Validate title length (max 64 characters)
    if len(data['title']) > 64:
        return False, f"Field 'title' exceeds max length of 64 characters ({len(data['title'])} characters)"
    
    # Rule 2: Top level id must be under 1000 and under 10000
    catalog_id = int(data['id'])
    if catalog_id < 1000:
        return False, f"Field 'id' must be greater than 1000, got {catalog_id}"
    
    if catalog_id >= 10000:
        return False, f"Field 'id' must be under 10000, got {catalog_id}"
    
    # Rule 3: Encounters must be greater than length 0
    if len(data['encounters']) == 0:
        return False, "Field 'encounters' array must have at least one element"
    
    # Validate each encounter in the encounters array
    for encounter_index, encounter in enumerate(data['encounters']):
        is_valid, error_msg = validate_encounter(encounter, encounter_index, catalog_id)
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
            print(f"✓ Data model is valid (validated {len(data.get('encounters', []))} encounter(s)).")
        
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
        print("Usage: python validate_encounters.py <path_to_json_file> [--validate-model]")
        print("\nOptions:")
        print("  --validate-model    Also validate against data model (id, title, code, encounters)")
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
