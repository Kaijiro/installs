#!/usr/bin/env bash
# Import Vivaldi speed dials and extensions from an exported JSON file.
# Run this on your new OS after installing Vivaldi.
# Usage: ./vivaldi-import.sh [path-to-export.json]

set -e

INPUT_FILE="${1:-vivaldi-export.json}"

echo "📥 Importing Vivaldi configuration..."
echo "   Input: $INPUT_FILE"
echo ""

if [[ ! -f "$INPUT_FILE" ]]; then
  echo "❌ Export file not found: $INPUT_FILE"
  echo "   Run vivaldi-export.sh on your old OS first."
  exit 1
fi

if ! command -v python3 &> /dev/null; then
  echo "❌ python3 is required but not installed"
  exit 1
fi

# Read and display the export
INPUT_FILE="$INPUT_FILE" python3 << 'PYTHON_SCRIPT'
import json
import os
import sys

input_file = os.environ.get("INPUT_FILE", "vivaldi-export.json")

with open(input_file) as f:
    data = json.load(f)

print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
print("📋 Found the following in your export:")
print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
print()

# Speed dials
if data.get("speed_dials"):
    print("🎯 Speed Dials:")
    for sd in data["speed_dials"]:
        print(f"   Folder: {sd['folder']}")
        for dial in sd["dials"]:
            print(f"      • {dial['name']}")
            print(f"        {dial['url']}")
    print()

# Extensions
if data.get("extensions"):
    print("🧩 Extensions to install:")
    for ext in data["extensions"]:
        print(f"   • {ext['name']}")
        print(f"     ID: {ext['id']}")
    print()
    print("   → To install: open Vivaldi → extensions page (ctrl+F12 or")
    print("     vivaldi://extensions) and search for each extension by name.")
    print()

# Bookmarks bar
if data.get("bookmarks_bar"):
    print("📑 Bookmarks Bar:")
    for bm in data["bookmarks_bar"]:
        print(f"   • {bm['name']} -> {bm['url']}")
    print()

print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
print()
print("📝 Manual steps to complete import:")
print()
print("1. Extensions:")
print("   Open vivaldi://extensions and install each extension listed above.")
print()
print("2. Speed Dials:")
print("   Open a new tab, click the + icon on empty speed dial slots,")
print("   and enter the URLs listed above.")
print()
print("3. Bookmarks (optional):")
print("   File → Import → Bookmarks and import your Bookmarks HTML file")
print("   exported from your old Vivaldi (Bookmarks manager → ⋮ → Export).")
print()
print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
PYTHON_SCRIPT

echo ""
echo "✅ Import guide complete!"
