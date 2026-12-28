"""Disabled-draft qualification for IQ Tunnel automatic release."""
import base64,hashlib,json,os,re,subprocess,sys,tempfile,urllib.request
from pathlib import Path
REPO="loudply0-eng/IQ-Tunnel-Builder"
INTENT="release-intent/iq-tunnel-stable.json"
MANIFEST="https://mahmoudaljuorany.store/updates/iq-tunnel/manifest.json"
PUBKEY="4eOsYpXniRBp1ZTJjq5c3HbDW8tCvWbv1fr5PLVl+sk="
def require(v,m):
    if not v: raise SystemExit("HELD: "+m)
def readurl(url, token=False):
    headers={"User-Agent":"iqt-qualified-release","Cache-Control":"no-cache, no-store","Pragma":"no-cache"}
    if token:
        require(url.startswith("https://api.github.com/repos/"+REPO+"/"),"GitHub API destination")
        headers["Authorization"]="Bearer "+os.environ["GH_TOKEN"]
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self,*args,**kwargs): return None
    op=urllib.request.build_opener(NoRedirect)
    with op.open(urllib.request.Request(url,headers=headers),timeout=25) as r:
        require(r.status==200 and r.geturl()==url,"non-exact HTTPS destination")
        data=r.read(1024*1024+1);require(len(data)<=1024*1024,"response size")
        return data
def api(path): return json.loads(readurl("https://api.github.com/repos/"+REPO+path, True))
def intent():
    p=Path(INTENT);require(p.is_file() and not p.is_symlink(),"intent absent")
    d=json.loads(p.read_bytes())
    require(set(d)=={"schema","enabled","source_sha","version","build_number","predecessor_sha256","qa_run_id","qa_workflow_blob_sha","owner_acceptance_receipt_sha256"},"intent schema")
    require(type(d["schema"]) is int and d["schema"]==1,"intent schema version")
    return d
def verify_stable(d):
    raw=readurl(MANIFEST);require(hashlib.sha256(raw).hexdigest()==d["predecessor_sha256"],"stable predecessor changed")
    m=json.loads(raw);require(type(m["build_number"]) is int and 0<=m["build_number"]<d["build_number"],"nonmonotonic build")
    require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",m["version"]) and tuple(map(int,d["version"].split(".")))>=tuple(map(int,m["version"].split("."))),"version downgrade")
    payload={k:m[k] for k in ("version","build_number","download_url","sha256")}
    payload["notes"]=m.get("notes","")
    require(re.fullmatch(r"[0-9a-f]{64}",m["sha256"]) and m["download_url"].startswith("https://mahmoudaljuorany.store/updates/iq-tunnel/"),"stable metadata")
    sig=base64.b64decode(m["signature"],validate=True);require(len(sig)==64,"signature size")
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
    Ed25519PublicKey.from_public_bytes(base64.b64decode(PUBKEY,validate=True)).verify(sig,json.dumps(payload,ensure_ascii=False,separators=(",",":")).encode("utf-8"))
    return raw
def validate_owner_environment():
    b=api("/branches/main");require(b["protected"] is True and b["commit"]["sha"]==os.environ["GITHUB_SHA"],"main protected/exact")
    e=api("/environments/iq-tunnel-production")
    require(e["id"]==28134997610 and e.get("can_admins_bypass") is False,"production environment identity/admin bypass")
    reviewers=[x for x in e["protection_rules"] if x["type"]=="required_reviewers"]
    require(len(reviewers)==1 and len(reviewers[0]["reviewers"])==1 and reviewers[0]["reviewers"][0]["type"]=="User" and reviewers[0]["reviewers"][0]["reviewer"]["id"]==277810005,"required owner reviewer")
    p=api("/environments/iq-tunnel-production/deployment-branch-policies")
    require(p["total_count"]==1 and p["branch_policies"][0]["name"]=="main" and p["branch_policies"][0].get("type","branch")=="branch","main-only environment")
def validate_qa(d):
    r=api("/actions/runs/"+str(d["qa_run_id"]))
    require(r["workflow_id"]==470486336 and r["conclusion"]=="success" and r["status"]=="completed" and r["head_branch"]=="main" and r["run_attempt"]==1,"qualified QA run")
    sha=r["head_sha"];require(re.fullmatch(r"[0-9a-f]{40}",sha),"QA head")
    w=api("/contents/.github/workflows/private-branch-qa.yml?ref="+sha)
    require(w["sha"]==d["qa_workflow_blob_sha"] and w["encoding"]=="base64","QA workflow blob pin")
    y=base64.b64decode(w["content"]).decode()
    require('test "$(git rev-parse HEAD)" = "'+d["source_sha"]+'"' in y,"QA source pin")
    j=api("/actions/runs/"+str(d["qa_run_id"])+"/jobs")
    require(j["total_count"]==1,"one QA job")
    q=j["jobs"][0];require(q["name"]=="qa" and q["conclusion"]=="success","QA job result")
    names={x["name"] for x in q["steps"] if x["conclusion"]=="success"}
    require({"Build the pinned official libXray Android AAR","Verify generated libXray Android binding signatures","Run flutter test","Build unsigned-for-production debug APK (no publishing)"}.issubset(names),"QA steps")
def validate():
    require(os.environ["GITHUB_REPOSITORY"]==REPO and os.environ["GITHUB_REF"]=="refs/heads/main" and os.environ["GITHUB_EVENT_NAME"]=="push" and os.environ["GITHUB_RUN_ATTEMPT"]=="1" and os.environ["GITHUB_ACTOR_ID"]=="277810005","owner main first push only")
    event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_bytes())
    before=event["before"];after=os.environ["GITHUB_SHA"]
    require(re.fullmatch(r"[0-9a-f]{40}",before) and before!="0"*40 and event["after"]==after,"push identity")
    files=subprocess.check_output(["git","diff","--name-only",before,after],text=True).splitlines()
    require(files==[INTENT],"intent-only protected change")
    d=intent()
    if d["enabled"] is False:
        print("QUALIFIED_RELEASE_DISABLED_NO_SIGN_NO_PUBLISH")
        return
    require(d["enabled"] is True,"disabled/malformed intent")
    require(re.fullmatch(r"[0-9a-f]{40}",d["source_sha"]),"source SHA")
    require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",d["version"]),"version")
    require(type(d["build_number"]) is int and d["build_number"]>17,"build number")
    require(type(d["qa_run_id"]) is int and d["qa_run_id"]>0,"QA ID")
    require(all(re.fullmatch(r"[0-9a-f]{64}",d[k]) for k in ("predecessor_sha256","owner_acceptance_receipt_sha256")),"predecessor/owner receipt pins")
    require(re.fullmatch(r"[0-9a-f]{40}",d["qa_workflow_blob_sha"]),"QA blob SHA")
    validate_owner_environment();validate_qa(d);verify_stable(d)
    # Receipt digest is a reference to separately reviewed owner/device acceptance;
    # it is not itself a proof of physical-device correctness.
    with open(os.environ["GITHUB_OUTPUT"],"a") as f:
        for k in ("source_sha","version","build_number","predecessor_sha256"): f.write(f"{k}={d[k]}\n")
        f.write("enabled=true\n")
    print("QUALIFIED_INTENT_VALIDATED_PRE_SIGN")
if __name__=="__main__":
    if sys.argv[1:]==["stable-only"]:
        verify_stable(intent()); print("EXACT_STABLE_PREDECESSOR_UNCHANGED")
    else: validate()
