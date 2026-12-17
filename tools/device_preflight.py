#!/usr/bin/env python3
"""Read-only local release readiness, no device commands, no credentials.
Run from Linux/macOS/Windows with Python 3. Exits 2 when --release requested and gates remain."""
from pathlib import Path
import argparse,json,os,platform,re,shutil,subprocess
root=Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser()
p.add_argument("--release",action="store_true",help="Fail if preliminary release gates remain open.")
args=p.parse_args()
cfg=(root/"export_presets.cfg").read_text()
def find(key):
 m=re.search(r"^"+re.escape(key)+r'="([^"]*)"',cfg,re.M)
 return m.group(1) if m else ""
def present(name):return shutil.which(name) is not None
godot=shutil.which("godot") or shutil.which("godot4")
version=subprocess.run([godot,"--version"],capture_output=True,text=True,timeout=10).stdout.strip() if godot else ""
sdk_candidates=[os.getenv("ANDROID_HOME"),os.getenv("ANDROID_SDK_ROOT"),str(Path.home()/"Library/Android/sdk"),str(Path.home()/"Android/Sdk")]
sdk=next((Path(p) for p in sdk_candidates if p and Path(p).is_dir()),None)
sdk_ready=bool(sdk and (sdk/"platforms").is_dir() and (sdk/"build-tools").is_dir() and (sdk/"platform-tools").is_dir())
data=Path(os.environ.get("XDG_DATA_HOME",str(Path.home()/".local/share")))
templates=[data/"godot/export_templates",Path.home()/"Library/Application Support/Godot/export_templates"]
template_dirs=[d for base in templates if base.is_dir() for d in base.iterdir() if d.is_dir()]
version_prefix=".".join(version.split(".")[:3]) if version else ""
matches=[d for d in template_dirs if version_prefix and d.name.startswith(version_prefix)]
android_template=any((d/"android_debug.apk").is_file() and (d/"android_release.apk").is_file() for d in matches)
ios_template=any((d/"ios.zip").is_file() for d in matches)
checks={
 "godot_version":version or "not found",
 "host_os":platform.system(),
 "android":{"sdk_dirs_present":sdk_ready,"java":present("java"),"adb":present("adb"),"matching_template_files":android_template},
 "ios":{"host_macos":platform.system()=="Darwin","xcodebuild":present("xcodebuild"),"matching_template_file":ios_template},
 "placeholder_identity":{"android_id":find("package/unique_name").startswith("com.example.") or not find("package/unique_name"),"ios_id":find("application/bundle_identifier").startswith("com.example.") or not find("application/bundle_identifier"),"team_id_missing":not bool(find("application/app_store_team_id")),"final_icon_not_configured":not bool(re.search(r'^config/icon="[^"]+"', (root/"project.godot").read_text(),re.M))},
 "notes":["Directories and command presence only; toolchain versions, signing, device permissions, store and account state are not proven.","No connected-device detection, signing, remote upload, or TestFlight action performed."]
}
blockers=[]
if not godot:blockers.append("Godot")
if not all(checks["android"].values()):blockers.append("Android local toolchain/template readiness")
if not all(checks["ios"].values()):blockers.append("iOS local toolchain/template readiness")
if any(checks["placeholder_identity"].values()):blockers.append("Final app identity/icon/signing details")
checks["preliminary_release_blockers"]=blockers
print(json.dumps(checks,ensure_ascii=False,indent=2))
raise SystemExit(2 if args.release and blockers else 0)
