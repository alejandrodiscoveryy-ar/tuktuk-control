"""Read-only photo pilot. No image files, tokens, paths or private IDs in logs."""
import io
import json
import math
import os
import sys
import urllib.request
import subprocess
import shutil
from PIL import Image, ImageChops, ImageStat, ImageDraw

Image.MAX_IMAGE_PIXELS = 2_000_000

def measure(source):
    with Image.open(io.BytesIO(source)) as raw:
        raw.load()
        if raw.format != "JPEG" or raw.mode != "RGB" or raw.width * raw.height > 2_000_000:
            return {"eligible": False, "reason": "unsupported_image"}
        if raw.getexif().get(274, 1) != 1:
            return {"eligible": False, "reason": "orientation_requires_review"}
        original = raw.copy()
        profile = raw.info.get("icc_profile")
    results = []
    for fmt, options in (
        ("WEBP", {"lossless": True, "method": 4}),
        ("WEBP", {"quality": 90, "method": 4}),
        ("WEBP", {"quality": 85, "method": 4}),
        ("JPEG", {"quality": 85, "optimize": True, "progressive": True}),
    ):
        output = io.BytesIO()
        if profile:
            options["icc_profile"] = profile
        original.save(output, format=fmt, **options)
        data = output.getvalue()
        with Image.open(io.BytesIO(data)) as candidate:
            candidate.load()
            if candidate.size != original.size or candidate.mode != original.mode:
                raise ValueError("dimensions_or_mode_changed")
            if profile and candidate.info.get("icc_profile") != profile:
                raise ValueError("color_profile_changed")
            mse = sum(ImageStat.Stat(ImageChops.difference(original, candidate)).sum2) / (3 * original.width * original.height)
        psnr = None if mse == 0 else 10 * math.log10(255**2 / mse)
        saving = 100 * (1 - len(data) / len(source))
        results.append({"format": fmt, "quality": options.get("quality", "lossless"),
                        "bytes": len(data), "saving_pct": round(saving, 2),
                        "pixel_identical": mse == 0, "psnr_db": None if psnr is None else round(psnr, 2),
                        "candidate_for_review": saving >= 15 and (mse == 0 or psnr >= 40)})
    if shutil.which("jpegtran"):
        for label, flags in (("optimized", ["-optimize"]), ("progressive", ["-optimize", "-progressive"])):
            data = subprocess.run(["jpegtran", "-copy", "all", *flags], input=source,
                                  stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                  check=True, timeout=15).stdout
            with Image.open(io.BytesIO(data)) as candidate:
                candidate.load()
                identical = (candidate.size == original.size and candidate.mode == original.mode
                             and ImageChops.difference(original, candidate).getbbox() is None)
                metadata_ok = candidate.info.get("icc_profile") == profile
                with Image.open(io.BytesIO(source)) as original_file:
                    metadata_ok = metadata_ok and candidate.info.get("exif") == original_file.info.get("exif")
                saving = 100 * (1 - len(data) / len(source))
                results.append({"format": "JPEG", "quality": label, "bytes": len(data),
                                "saving_pct": round(saving, 2), "pixel_identical": identical,
                                "metadata_ok": metadata_ok,
                                "candidate_for_review": identical and metadata_ok and saving >= 5})
    return {"eligible": True, "width": original.width, "height": original.height,
            "original_bytes": len(source), "options": results}

def self_test():
    im = Image.new("RGB", (720, 720), "white")
    draw = ImageDraw.Draw(im)
    for x in range(0,720,12):
        draw.rectangle((x,0,x+6,719), fill=(x%256,100,(x*3)%256))
    data = io.BytesIO()
    im.save(data, "JPEG", quality=95)
    result = measure(data.getvalue())
    assert result["eligible"] and result["width"] == 720
    assert result["options"][0]["pixel_identical"]
    assert all("saving_pct" in option for option in result["options"])
    print("Synthetic codec and pixel-equivalence tests passed.")

def remote_pilot():
    endpoint = "https://vvxvnywzgtqhlaqpxyqh.supabase.co/functions/v1/tuktuk-photo-optimization-readonly-pilot"
    audience = "tuktuk-photo-optimization-pilot-20261209"
    from urllib.parse import urlencode
    token_url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"] + "&" + urlencode({"audience": audience})
    request = urllib.request.Request(token_url, headers={"Authorization": "Bearer " + os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]})
    with urllib.request.urlopen(request, timeout=15) as response:
        token = json.load(response)["value"]
    for band in range(1,11):
        try:
            req = urllib.request.Request(endpoint, data=json.dumps({"sample": band}).encode(),
                headers={"Authorization": "Bearer " + token, "Content-Type":"application/json"}, method="POST")
            with urllib.request.urlopen(req, timeout=25) as response:
                if response.headers.get_content_type() != "image/jpeg":
                    raise ValueError("unexpected_content_type")
                data = response.read(1_000_001)
                if len(data)>1_000_000:
                    raise ValueError("size_limit")
            result = measure(data)
            print(json.dumps({"sample": band, **result}, separators=(",",":")), flush=True)
        except urllib.error.HTTPError as exc:
            # Never print raw response bodies or bearer credentials.
            detail = {}
            try:
                parsed = json.loads(exc.read(2048))
                detail = {k: v for k, v in parsed.items() if k in ("stage", "error") and isinstance(v, str) and len(v) < 80 and v.replace("_", "").isalnum()}
            except Exception:
                pass
            print(json.dumps({"sample": band, "http": exc.code, **detail}), flush=True)
            raise SystemExit(2) from None
        except Exception:
            print(json.dumps({"sample": band, "error": "sample_failed"}), flush=True)
            raise SystemExit(2) from None

if __name__ == "__main__":
    try:
        self_test()
        if "--remote" in sys.argv:
            remote_pilot()
    except Exception:
        print("Pilot failed; no files written.", file=sys.stderr)
        sys.exit(1)
