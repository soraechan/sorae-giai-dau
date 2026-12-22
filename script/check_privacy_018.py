"""Static regression check for privacy layout; does not render a browser."""
from pathlib import Path
import re
import sys
import zipfile
root = Path(__file__).resolve().parents[1]
component = "assets/javascripts/discourse/components/sorae-privacy.gjs"
css = (root / "assets/stylesheets/sorae-giai-dau.scss").read_text()
js = (root / component).read_text()
assert 'class="sorae-privacy-option"' in js
assert '<span>{{f.label}}</span>' in js
assert 'name="rotate"' in js and 'data-no-draft="true"' in js
assert "grid-template-columns: 18px minmax(0, 1fr)" in css
assert re.search(r'form label\.sorae-privacy-option > input\[type="checkbox"\]\s*\{[^}]*width: 18px; min-width: 18px; max-width: 18px;',css)
assert re.search(r'@media \(max-width: 700px\)\s*\{\s*\.sorae-privacy-grid \{ grid-template-columns: minmax\(0, 1fr\);',css)
if len(sys.argv)>1:
    with zipfile.ZipFile(sys.argv[1]) as z:
        old = z.read("sorae-giai-dau/" + component).decode()
        assert js.split("<template>",1)[0] == old.split("<template>",1)[0], "privacy methods changed"
        for n in z.namelist():
            if n.startswith(("sorae-giai-dau/db/","sorae-giai-dau/config/")) and not n.endswith("/"):
                assert (root / n.split("/",1)[1]).read_bytes() == z.read(n), n
print("PASS privacy checkbox grid and mobile wrap" + (", same component action logic and unchanged db/config" if len(sys.argv)>1 else ""))
