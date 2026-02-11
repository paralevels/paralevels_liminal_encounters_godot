#!/usr/bin/env python3


import json
import sys

def print_scene_data(data):
    """
    Format and print scene data from a Python dict.
    
    Args:
        data: Python dict containing the scene data
    """
    # Print title
    print(data['title'])
    
    # Print character in parentheses
    if '_character' in data:
        print(f"({data['_character']})")
    
    # Skip a line
    print()
    
    # Loop through scenes
    for scene in data['scenes']:
        if not 'dialogue' in scene:
            continue

        # Print dialogue
        print(scene['dialogue'])
        
        # Print setting in parentheses if it exists
        if '_setting' in scene:
            print(f"({scene['_setting']})")
        
        # Skip a line after each scene
        print()


def main():
    """Main function to handle command-line usage."""
    if len(sys.argv) > 1:
        # Read from file specified as command-line argument
        filename = sys.argv[1]
        try:
            with open(filename, 'r', encoding='utf-8') as f:
                data = json.load(f)
                print_scene_data(data)
        except FileNotFoundError:
            print(f"Error: File '{filename}' not found.")
            sys.exit(1)
        except json.JSONDecodeError as e:
            print(f"Error: Invalid JSON in file '{filename}': {e}")
            sys.exit(1)
    else:
        print("Usage: python print_encounter.py <json_file>")

if __name__ == "__main__":
    main()
