"""One-time lossless optimization. No images, credentials, identifiers or paths in logs."""
import base64
import hashlib
import io
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from urllib.parse import urlencode
from PIL import Image, ImageChops, ImageDraw

Image.MAX_IMAGE_PIXELS = 2_000_000
ENDPOINT = "https://vvxvnywzgtqhlaqpxyqh.supabase.co/functions/v1/tuktuk-photo-optimization-readonly-pilot"
AUDIENCE = "tuktuk-photo-lossless-apply-20261209"

def digest(data):
    return hashlib.sha256(data).hexdigest()

def best_lossless(source):
    with Image.open(io.BytesIO(source)) as raw:
        raw.load()
        if raw.format != "JPEG" or raw.mode != "RGB" or raw.width * raw.height > 2_000_000:
            return None
        if raw.getexif().get(274, 1) != 1:
            return None
        original = raw.copy()
        meta = {k: raw.info.get(k) for k in ("icc_profile", "exif", "comment", "xmp", "dpi")}
        original_markers = [(tag, payload) for tag, payload in raw.applist if tag not in ("APP0", "APP14")]
    best = None
    for flags in (["-optimize"], ["-optimize", "-progressive"]):
        candidate = subprocess.run(["jpegtran","-copy","all",*flags], input=source,
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True, timeout=15).stdout
        if len(candidate)*100 > len(source)*95:
            continue
        with Image.open(io.BytesIO(candidate)) as result:
            result.load()
            if result.format != "JPEG" or result.mode != original.mode or result.size != original.size:
                continue
            if ImageChops.difference(original,result).getbbox() is not None:
                continue
            if any(result.info.get(k)!=v for k,v in meta.items()):
                continue
            markers = [(tag,payload) for tag,payload in result.applist if tag not in ("APP0","APP14")]
            if markers != original_markers:
                continue
        if best is None or len(candidate)<len(best):
            best = candidate
    return best

def self_test():
    im = Image.new("RGB",(720,720),"white")
    d = ImageDraw.Draw(im)
    for x in range(0,720,12):
        d.rectangle((x,0,x+6,719),fill=(x%256,100,(x*3)%256))
    out = io.BytesIO()
    im.save(out,"JPEG",quality=95,optimize=False)
    src = out.getvalue()
    candidate = best_lossless(src)
    assert candidate is not None and len(candidate)*100<=len(src)*95
    with Image.open(io.BytesIO(src)) as a, Image.open(io.BytesIO(candidate)) as b:
        assert a.size==b.size and a.tobytes()==b.tobytes()
    assert best_lossless(candidate) is None or len(best_lossless(candidate))*100<=len(candidate)*95
    print("Lossless codec and exact pixel tests passed.",flush=True)

class API:
    def __init__(self):
        self.token = None
        self.token_at = 0
    def get_token(self):
        if self.token and time.monotonic()-self.token_at<100:
            return self.token
        url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"] + "&" + urlencode({"audience":AUDIENCE})
        request = urllib.request.Request(url,headers={"Authorization":"Bearer "+os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]})
        with urllib.request.urlopen(request,timeout=20) as response:
            self.token=json.load(response)["value"]
        self.token_at=time.monotonic()
        return self.token
    def call(self, body, binary=False):
        request=urllib.request.Request(ENDPOINT,data=json.dumps(body,separators=(",",":")).encode(),
            headers={"Authorization":"Bearer "+self.get_token(),"Content-Type":"application/json"},method="POST")
        with urllib.request.urlopen(request,timeout=50) as response:
            if binary:
                if response.headers.get_content_type()!="image/jpeg":
                    raise ValueError("unexpected_content_type")
                data=response.read(1_000_001)
                if not data or len(data)>1_000_000:
                    raise ValueError("source_size")
                return data
            return json.loads(response.read(16_384))
    def ready(self):
        # The exact workflow run is authorized after it is created. Never print responses.
        for _ in range(12):
            try:
                return self.call({"action":"ready"})
            except urllib.error.HTTPError as exc:
                if exc.code not in (401,403,404,410,503):
                    raise
                time.sleep(5)
        raise ValueError("authorization_not_ready")

def apply():
    api=API()
    ready=api.ready()
    count=ready["count"]
    if not isinstance(count,int) or not 1<=count<=300:
        raise ValueError("candidate_limit")
    stats={"reviewed":0,"unchanged":0,"applied":0,"skipped":0,"saved_bytes":0}
    print(json.dumps({"candidates":count}),flush=True)
    for idx in range(1,count+1):
        try:
            source=api.call({"action":"source","sample":idx},binary=True)
        except urllib.error.HTTPError as exc:
            if exc.code==409:
                stats["reviewed"]+=1
                stats["skipped"]+=1
                continue
            print(json.dumps({"stopped":"source_http","http":exc.code,**stats}),flush=True)
            raise SystemExit(2) from None
        stats["reviewed"]+=1
        try:
            best=best_lossless(source)
        except (OSError,ValueError,subprocess.SubprocessError,Image.DecompressionBombError):
            stats["skipped"]+=1
            continue
        if best is None:
            stats["unchanged"]+=1
        else:
            try:
                r=api.call({"action":"apply","sample":idx,"source_sha":digest(source),
                     "optimized_sha":digest(best),"data":base64.b64encode(best).decode("ascii")})
            except urllib.error.HTTPError as exc:
                print(json.dumps({"stopped":"apply_http","http":exc.code,**stats}),flush=True)
                raise SystemExit(2) from None
            if r.get("applied") is True and r.get("saved_bytes")==len(source)-len(best):
                stats["applied"]+=1
                stats["saved_bytes"]+=r["saved_bytes"]
            elif r.get("applied") is False and r.get("reason") in ("busy","source_changed_or_protected","invalid","source_changed"):
                stats["skipped"]+=1
            elif r.get("reason")=="connection_pressure":
                print(json.dumps({"stopped":"connection_pressure",**stats}),flush=True)
                raise SystemExit(3)
            else:
                print(json.dumps({"stopped":"unconfirmed_result",**stats}),flush=True)
                raise SystemExit(2)
        if idx%10==0 or idx==count:
            print(json.dumps(stats),flush=True)
        time.sleep(0.12)
    print(json.dumps({"completed":True,**stats}),flush=True)

if __name__=="__main__":
    try:
        self_test()
        if "--apply" in sys.argv:
            apply()
    except Exception:
        print("Optimization stopped safely; no private details logged.",file=sys.stderr)
        sys.exit(1)
