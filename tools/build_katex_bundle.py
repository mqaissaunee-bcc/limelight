#!/usr/bin/env python3
"""Rebuild Limelight/KaTeXBundle.html from a KaTeX release.

The math tool renders LaTeX with KaTeX inside an offscreen web view. Everything it
needs (script, styles, fonts) is packed into one HTML file so the app works with no
network access. Run this to move to a newer KaTeX:

    npm pack katex@latest            # downloads katex-<version>.tgz
    tar xzf katex-*.tgz              # unpacks to ./package
    python3 tools/build_katex_bundle.py package/dist Limelight/KaTeXBundle.html
"""
import base64
import re
import sys
from pathlib import Path

PAGE = """<!doctype html>
<html><head><meta charset="utf-8">
<!-- KaTeX %(version)s, packed by tools/build_katex_bundle.py. Do not edit by hand. -->
<style>
%(css)s

html,body{margin:0;padding:0;background:transparent;}
#math{display:inline-block;padding:6px 8px;white-space:nowrap;}
</style>
<script>%(js)s</script>
</head><body>
<span id="math"></span>
<script>
// Render `latex` into #math at the given pixel size and CSS color.
// Returns JSON {width,height} of the rendered box (ceil'd), or {error}.
function renderMath(latex, fontSize, color){
  var el = document.getElementById('math');
  el.style.fontSize = fontSize + 'px';
  el.style.color = color;
  try {
    katex.render(latex, el, {displayMode:true, throwOnError:false});
  } catch(e){
    return JSON.stringify({error:String(e)});
  }
  var r = el.getBoundingClientRect();
  return JSON.stringify({width:Math.ceil(r.width), height:Math.ceil(r.height)});
}
</script>
</body></html>
"""


def main(dist, out):
    dist = Path(dist)
    js = (dist / "katex.min.js").read_text(encoding="utf-8").strip()
    css = (dist / "katex.min.css").read_text(encoding="utf-8").strip()
    version = re.search(r'version:"([0-9.]+)"', js).group(1)

    def font_face(match):
        """Keep only the woff2 font, embedded in the page; drop the file fallbacks."""
        block = match.group(0)
        name = re.search(r"url\(fonts/([A-Za-z0-9_-]+\.woff2)\)", block).group(1)
        data = base64.b64encode((dist / "fonts" / name).read_bytes()).decode("ascii")
        return re.sub(r"src:[^}]*", 'src:url(data:font/woff2;base64,%s) format("woff2")' % data, block)

    css, count = re.subn(r"@font-face\{[^}]*\}", font_face, css)
    if count == 0 or "url(fonts/" in css:
        sys.exit("could not embed the fonts: KaTeX's stylesheet has changed shape")
    if "</script" in js.lower() or "</style" in css.lower():
        sys.exit("KaTeX's files contain a closing tag that would break the page")
    Path(out).write_text(PAGE % {"version": version, "css": css, "js": js}, encoding="utf-8")
    print("wrote %s: KaTeX %s, %d fonts embedded" % (out, version, count))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
