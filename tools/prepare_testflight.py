#!/usr/bin/env python3
"""Produce a fresh iOS Xcode project for internal TestFlight. No signing/upload."""
import argparse, json, os, platform, re, shutil, subprocess, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ICON = "res://assets/branding/TILTOTIL-icon-1024.png"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--id", dest="bundle", help="Approved unique iOS Bundle ID")
parser.add_argument("--team", help="Approved Apple developer Team ID (10 chars)")
parser.add_argument("--version", default="1.0", help="App Store version; confirm first")
parser.add_argument("--build", default="8", help="Build number greater than existing uploads")
parser.add_argument("--out", type=Path, help="New or empty output directory outside source")
parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
parser.add_argument("--device-qa", action="store_true", help="Enable the bounded local QA report for an internal-only build")
parser.add_argument("--check-only", action="store_true", help="Validate local configuration, no export")
args = parser.parse_args()
def stop(message):
    parser.error(message)
def validate_png(path):
    import struct
    with path.open("rb") as f:
        header = f.read(33)
    if (len(header) != 33 or header[:8] != b"\x89PNG\r\n\x1a\n"
            or header[12:16] != b"IHDR"
            or struct.unpack(">II", header[16:24]) != (1024, 1024)
            or header[24:26] != b"\x08\x02"):
        stop("The 1024x1024 iOS icon must be opaque 8-bit RGB PNG")
    # PNG truecolor may technically have a tRNS chunk; reject it too.
    with path.open("rb") as f:
        f.read(8)
        while True:
            data = f.read(8)
            if len(data) != 8:
                stop("Incomplete PNG")
            size, kind = struct.unpack(">I4s", data)
            if kind == b"tRNS":
                stop("Transparent PNG not allowed")
            f.seek(size + 4, 1)
            if kind == b"IEND":
                break
def preset_for_ios(config):
    selected = config.split("[preset.1]\n", 1)[1].split("[preset.2]\n", 1)[0]
    selected = "[preset.0]\n" + selected.replace("[preset.1.options]", "[preset.0.options]")
    for expected in ('name="iOS"', 'platform="iOS"', 'custom_features=""',
                     f'icons/icon_1024x1024="{ICON}"',
                     f'icons/app_store_1024x1024="{ICON}"',
                     'application/export_project_only=true'):
        if expected not in selected:
            stop(f"Missing normal iOS preset option: {expected}")
    return selected
def set_option(config, key, value):
    pattern = "^" + re.escape(key) + '="[^"\n]*"$'
    result, count = re.subn(pattern, lambda _: f'{key}="{value}"', config, flags=re.M)
    if count != 1:
        stop(f"Expected exactly one {key}")
    return result
validate_png(ROOT / ICON.removeprefix("res://"))
project = (ROOT / "project.godot").read_text()
if 'config/name="TILTOTIL!!"' not in project or f'config/icon="{ICON}"' not in project:
    stop("Project branding mismatch")
preset = preset_for_ios((ROOT / "export_presets.cfg").read_text())
if args.check_only:
    print("PASS: source branding, opaque RGB 1024x1024 icon and normal iOS export preset")
    raise SystemExit(0)

if not args.bundle or not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", args.bundle):
    stop("Supply an approved reverse-DNS Bundle ID")
if args.bundle.lower().startswith(("com.example.", "example.")) or args.bundle.lower().endswith(".qa"):
    stop("Placeholder or isolated QA bundle cannot be used for the normal TestFlight build")
if not args.team or not re.fullmatch(r"[A-Z0-9]{10}", args.team):
    stop("Supply an approved Apple Team ID")
if not re.fullmatch(r"\d+\.\d+(?:\.\d+)?", args.version):
    stop("Invalid version")
if not re.fullmatch(r"[1-9]\d*", args.build):
    stop("Invalid build number")
if args.out is None:
    stop("Supply --out")
out = args.out.resolve()
if out in (ROOT, ROOT.parent) or ROOT in out.parents:
    stop("Output must be outside the source project")
if out.exists() and (not out.is_dir() or any(out.iterdir())):
    stop("Output directory must be empty")
if platform.system() != "Darwin" or not shutil.which("xcodebuild"):
    stop("macOS + Xcode required; native iOS export not performed")
godot = shutil.which(args.godot)
if not godot:
    stop("Godot executable not found")
version = subprocess.check_output([godot, "--version"], text=True).strip()
if version != "4.8.stable.official.6b1d9928d":
    stop("Use the tested Godot 4.8 stable build and matching official export templates (found " + version + ")")
subprocess.run(["xcodebuild", "-version"], check=True)
subprocess.run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], check=True)
for key, value in (
    ("application/app_store_team_id", args.team),
    ("application/bundle_identifier", args.bundle),
    ("application/short_version", args.version),
    ("application/version", args.build),
):
    preset = set_option(preset, key, value)
if args.device_qa:
    preset = set_option(preset, "custom_features", "device_qa")
out.mkdir(parents=True, exist_ok=True)
def run(command, label):
    p = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (out / f"{label}.log").write_text(p.stdout)
    if p.returncode or re.search(r"^(?:SCRIPT ERROR:|ERROR:)", p.stdout, re.M):
        raise SystemExit(f"{label} failed: inspect {label}.log")
with tempfile.TemporaryDirectory(prefix="tiltotil-ios-") as temp:
    tmp = Path(temp)
    for d in ("assets", "scripts"):
        shutil.copytree(ROOT / d, tmp / d)
    for name in ("main.tscn", "project.godot"):
        shutil.copy2(ROOT / name, tmp / name)
    pj = tmp / "project.godot"
    pj.write_text(set_option(pj.read_text(), "config/version", args.version))
    (tmp / "export_presets.cfg").write_text(preset)
    run([godot, "--headless", "--path", temp, "--editor", "--import", "--quit"], "import")
    run([godot, "--headless", "--path", temp, "--export-release", "iOS", str(out / "TILTOTIL.ipa")], "export")
projects = list(out.rglob("*.xcodeproj/project.pbxproj"))
if len(projects) != 1:
    raise SystemExit("Expected one exported Xcode project; inspect export.log")
project_file = projects[0]
if args.bundle not in project_file.read_text():
    raise SystemExit("Requested bundle identifier not found in generated Xcode project")
# Check the generated icon catalog exists; recipient must inspect the actual Xcode icon and archive.
icons = list(out.rglob("AppIcon.appiconset/Contents.json"))
if not icons:
    raise SystemExit("AppIcon catalog not found; inspect exported project")
report = {
    "status": "Xcode source exported; NOT signed, archived or uploaded",
    "bundle": args.bundle, "version": args.version, "build": args.build,
    "project": str(project_file.parent.relative_to(out)),
    "app_icon_catalogs": [str(p.relative_to(out)) for p in icons],
    "godot": version,
    "internal_device_qa": args.device_qa,
}
(out / "export-result.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report, indent=2))
