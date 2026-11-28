#!/usr/bin/env bash
# Platform-independent repository checks (runs on Linux/Docker and macOS).
set -euo pipefail
cd "$(dirname "$0")/.."
echo "ShellCheck";    shellcheck -x Scripts/*.sh Scripts/release/*.sh
echo "Homebrew script tests"; bash Scripts/release/test-homebrew-scripts.sh
echo "Signing script tests"; bash Scripts/release/test-signing-scripts.sh
echo "JSON";          for f in .devcontainer/devcontainer.json .vscode/*.json; do python3 -m json.tool "$f" >/dev/null; done
echo "Property lists"; python3 -c 'import plistlib; [plistlib.load(open(f,"rb")) for f in ("Info.plist","MacSnip.entitlements")]'
echo "Localization keys"
python3 - <<'PY'
import re, sys
def keys(lang):
    with open(f"Sources/MacSnip/Resources/{lang}.lproj/Localizable.strings", encoding="utf-8") as f:
        return re.findall(r'^"([^"]+)"\s*=', f.read(), re.M)
en, de = keys("en"), keys("de")
if sorted(en) != sorted(de) or len(en) != len(set(en)):
    sys.exit(f"localization mismatch: {set(en) ^ set(de)}")
print(f"  {len(en)} keys in en and de")
PY
if command -v markdownlint-cli2 >/dev/null; then echo "Markdown"; markdownlint-cli2 "**/*.md" "#build.noindex" "#dist"; fi
echo "Repository checks passed."
