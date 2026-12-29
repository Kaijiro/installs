#!/usr/bin/env bash
# Export Vivaldi speed dials and extensions list to a JSON file.
# Run this on your current OS before switching.
# Output: ./vivaldi-export.json (in the current directory)

set -e

OUTPUT_FILE="${1:-vivaldi-export.json}"
# Arch (XDG) first, macOS second: the profile lives in one of these depending on the OS
VIVALDI_CANDIDATES=(
  "$HOME/.config/vivaldi/Default"
  "$HOME/Library/Application Support/Vivaldi/Default"
)
VIVALDI_DIR=""
for candidate in "${VIVALDI_CANDIDATES[@]}"; do
  if [[ -d "$candidate" ]]; then
    VIVALDI_DIR="$candidate"
    break
  fi
done

echo "📤 Exporting Vivaldi configuration..."
echo "   Output: $OUTPUT_FILE"
echo ""

if [[ -z "$VIVALDI_DIR" ]]; then
  echo "❌ Vivaldi profile not found in any of:"
  printf '     %s\n' "${VIVALDI_CANDIDATES[@]}"
  echo "   Is Vivaldi installed and has it been launched at least once?"
  exit 1
fi
echo "   Profile: $VIVALDI_DIR"

# Check for required tools
if ! command -v python3 &> /dev/null; then
  echo "❌ python3 is required but not installed"
  exit 1
fi

# Export using Python for reliable JSON parsing
OUTPUT_FILE="$OUTPUT_FILE" VIVALDI_DIR="$VIVALDI_DIR" python3 << 'PYTHON_SCRIPT'
import json
import os
import sys

vivaldi_dir = os.environ["VIVALDI_DIR"]
output_file = os.environ.get("OUTPUT_FILE", "vivaldi-export.json")

export_data = {
    "version": "1.0",
    "speed_dials": [],
    "extensions": [],
    "bookmarks_bar": []
}

# --- Extract Speed Dials from Bookmarks ---
bookmarks_file = os.path.join(vivaldi_dir, "Bookmarks")
if os.path.exists(bookmarks_file):
    try:
        with open(bookmarks_file) as f:
            bookmarks = json.load(f)

        def find_speeddial_folder(node):
            """Recursively find folders marked as Speeddial."""
            if isinstance(node, dict):
                meta = node.get("meta_info", {})
                if meta.get("Speeddial") == "true":
                    folder_name = node.get("name", "Unnamed")
                    speed_dials = []
                    for child in node.get("children", []):
                        if child.get("type") == "url":
                            speed_dials.append({
                                "name": child.get("name", ""),
                                "url": child.get("url", "")
                            })
                    return [{
                        "folder": folder_name,
                        "guid": node.get("guid", ""),
                        "dials": speed_dials
                    }]
                for child in node.get("children", []):
                    result = find_speeddial_folder(child)
                    if result:
                        return result
            return None

        roots = bookmarks.get("roots", {})
        for root_name, root_node in roots.items():
            result = find_speeddial_folder(root_node)
            if result:
                export_data["speed_dials"] = result
                break

        # Also extract bookmark bar for reference
        bookmark_bar = roots.get("bookmark_bar", {})
        for child in bookmark_bar.get("children", []):
            if child.get("type") == "url":
                export_data["bookmarks_bar"].append({
                    "name": child.get("name", ""),
                    "url": child.get("url", "")
                })
    except Exception as e:
        print(f"Warning: Could not parse Bookmarks: {e}", file=sys.stderr)

# --- Extract Extensions from Preferences ---
prefs_file = os.path.join(vivaldi_dir, "Preferences")
if os.path.exists(prefs_file):
    try:
        with open(prefs_file) as f:
            prefs = json.load(f)

        ext_settings = prefs.get("extensions", {}).get("settings", {})
        # Built-in Vivaldi/Chromium extension IDs to skip
        builtin_ids = {
            "mhjfbmdgcfjbbpaeojofohoefgiehjai",  # Chromium PDF Viewer
            "mpognobbkildjkofajifpdfhcoklimli",  # Vivaldi
            "jffbochibkahlbbmanpmndnhmeliecah",  # Vivaldi Picture-in-Picture
            "lglfeioladcfajpjdnghbfgohdihdnfl",  # Vivaldi Theme Store
        }
        for ext_id, settings in ext_settings.items():
            if ext_id in builtin_ids:
                continue
            manifest = settings.get("manifest", {})
            export_data["extensions"].append({
                "id": ext_id,
                "name": manifest.get("name", "Unknown"),
                "version": manifest.get("version", "Unknown")
            })
    except Exception as e:
        print(f"Warning: Could not parse Preferences: {e}", file=sys.stderr)

# Write output
with open(output_file, "w") as f:
    json.dump(export_data, f, indent=2)

print(f"✅ Exported to {output_file}")
print(f"   Speed dial folders: {len(export_data['speed_dials'])}")
for sd in export_data["speed_dials"]:
    print(f"      - {sd['folder']}: {len(sd['dials'])} dials")
print(f"   Extensions: {len(export_data['extensions'])}")
for ext in export_data["extensions"]:
    print(f"      - {ext['name']} ({ext['id']})")
print(f"   Bookmarks bar: {len(export_data['bookmarks_bar'])} items")
PYTHON_SCRIPT

echo ""
echo "✅ Export complete!"
echo "   Review $OUTPUT_FILE and commit it to your repo."
