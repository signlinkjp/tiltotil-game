#!/usr/bin/env python3
"""Local QA export helper. Never signs for release, installs on a device, uploads,
or chooses an existing app identity. Android export uses development signature;
iOS generates Xcode project; actual iOS build/signing in Xcode on user's Mac."""
import argparse, hashlib, json, os, pathlib, platform, re, shutil, subprocess, sys, tempfile
root=pathlib.Path(__file__).resolve().parent.parent
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("platform",choices=("android","ios"))
parser.add_argument("--out",type=pathlib.Path,required=True)
parser.add_argument("--id",dest="bundle_id",help="isolated developer-approved QA app id ending .qa")
parser.add_argument("--team",help="iOS only: approved Apple Team ID (not a credential)")
parser.add_argument("--godot",default=os.environ.get("GODOT","godot"))
args=parser.parse_args()
out=args.out.resolve()
if out==root or root in out.parents:
    parser.error("output must be outside source project")
if out.exists() and (not out.is_dir() or any(out.iterdir())):
    parser.error("output directory must be empty (no overwrite)")
bundle=args.bundle_id or ("com.example.tiltotil.qa" if args.platform=="android" else "")
if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)+\.qa",bundle):
    parser.error("use a distinct QA id ending .qa, not a production app id")
if args.platform=="ios":
    if platform.system()!="Darwin" or not shutil.which("xcodebuild"):
        parser.error("iOS requires macOS and Xcode; no native build performed")
    if not args.team or not re.fullmatch(r"[A-Z0-9]{10}",args.team):
        parser.error("supply the approved Apple Team ID")
godot=shutil.which(args.godot)
if not godot:parser.error("Godot executable not found")
version=subprocess.run([godot,"--version"],capture_output=True,text=True,check=True).stdout.strip()
if not version.startswith("4.8."):
    parser.error(f"Godot 4.8 and matching export templates required; found {version}")
out.mkdir(parents=True,exist_ok=True)
def run(command,name):
    p=subprocess.run(command,capture_output=True,text=True)
    log=p.stdout+p.stderr
    (out/(name+".log")).write_text(log)
    # Godot may fail an export without a useful result; require exit status and file.
    if p.returncode or re.search(r"^(?:SCRIPT ERROR:|ERROR:)",log,re.M):
        print(f"{name}: failed, inspect {name}.log",file=sys.stderr)
        raise SystemExit(1)
with tempfile.TemporaryDirectory(prefix="tilt-qa-") as tmp:
    p=pathlib.Path(tmp)
    for d in ("assets","scripts"):shutil.copytree(root/d,p/d)
    for f in ("main.tscn","project.godot"):shutil.copy2(root/f,p/f)
    preset=(root/"export_presets.cfg").read_text()
    # Use only intended QA preset from trusted source; never modify original project.
    idx=2 if args.platform=="android" else 3
    selected=preset.split(f"[preset.{idx}]\n",1)[1].split(f"[preset.{idx+1}]\n",1)[0]
    selected="[preset.0]\n"+selected.replace(f"[preset.{idx}.options]","[preset.0.options]")
    selected=selected.replace('com.example.tiltotil.qa',bundle)
    if args.platform=="ios":
        selected=selected.replace('application/app_store_team_id=""',f'application/app_store_team_id="{args.team}"')
    (p/"export_presets.cfg").write_text(selected)
    run([godot,"--headless","--path",tmp,"--editor","--import","--quit"],"import")
    if args.platform=="android":
        target=out/"TiltQA.apk"
        run([godot,"--headless","--path",tmp,"--export-debug","Android Device QA",str(target)],"export")
        if not target.is_file() or target.stat().st_size<=0:
            raise SystemExit("Android export did not produce APK")
        import zipfile
        with zipfile.ZipFile(target) as z:
            if z.testzip() or "AndroidManifest.xml" not in z.namelist() or not any(n.startswith("lib/arm64-v8a/") and n.endswith(".so") for n in z.namelist()):
                raise SystemExit("APK content validation failed")
        # Native signature verification requires Android SDK's apksigner.
        sdk=os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME")
        candidates=sorted(pathlib.Path(sdk).glob("build-tools/*/apksigner"),reverse=True) if sdk else []
        signer=shutil.which("apksigner") or (str(candidates[0]) if candidates else None)
        if not signer:raise SystemExit("APK exists; signature unverified (apksigner not found)")
        run([signer,"verify","--verbose",str(target)],"signature")
        result={"type":"development APK","size_bytes":target.stat().st_size,"sha256":hashlib.sha256(target.read_bytes()).hexdigest(),"signature_verified":True}
    else:
        target=out/"TiltQA.ipa"
        run([godot,"--headless","--path",tmp,"--export-debug","iOS Device QA",str(target)],"export")
        projects=list(out.rglob("*.xcodeproj/project.pbxproj"))
        if not projects:raise SystemExit("Xcode project not found; export not verified")
        result={"type":"Xcode project (not built/signed IPA)","project":str(projects[0].parent.relative_to(out))}
    result.update({"godot":version,"qa_id":bundle,"device_installation":"not performed","store_upload":"not performed"})
    (out/"build-result.json").write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps(result,indent=2))
